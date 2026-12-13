-- Install once in a new Azure SQL database (compatibility level 130+).
CREATE TABLE dbo.account_stage (
    run_id uniqueidentifier NOT NULL,
    account_id uniqueidentifier NOT NULL,
    account_name nvarchar(160) NULL,
    version_number bigint NOT NULL,
    delete_flag varchar(8) NULL
);
CREATE INDEX ix_run ON dbo.account_stage(run_id,account_id,version_number);
CREATE TABLE dbo.account_state (
    account_id uniqueidentifier PRIMARY KEY,
    account_name nvarchar(160) NULL,
    version_number bigint NOT NULL,
    deleted bit NOT NULL
);
CREATE TABLE dbo.completed (
    batch nvarchar(128) PRIMARY KEY,
    run_id uniqueidentifier NOT NULL,
    finished_at datetime2 NOT NULL DEFAULT SYSUTCDATETIME()
);
GO
CREATE VIEW dbo.current_accounts AS
SELECT account_id, account_name, version_number FROM dbo.account_state WHERE deleted=0;
GO
CREATE PROCEDURE dbo.check_model @model nvarchar(max)
AS
BEGIN
    DECLARE @attrs nvarchar(max);
    SELECT @attrs=JSON_QUERY(value,'$.attributes')
    FROM OPENJSON(@model,'$.entities') WHERE JSON_VALUE(value,'$.name')='account';
    IF @@ROWCOUNT <> 1 OR @attrs IS NULL OR (SELECT COUNT(*) FROM OPENJSON(@attrs)) <> 4
       OR EXISTS (
           SELECT * FROM (VALUES ('0','Id','guid'),('1','name','string'),
               ('2','versionnumber','int64'),('3','IsDelete','boolean')) expected(pos,field,kind)
           EXCEPT
           SELECT [key] COLLATE DATABASE_DEFAULT, JSON_VALUE(value,'$.name'), JSON_VALUE(value,'$.dataType')
           FROM OPENJSON(@attrs)
       )
        THROW 51009, 'Unexpected account layout in model.json', 1;
END;
GO
CREATE PROCEDURE dbo.apply_accounts @run_id uniqueidentifier, @batch nvarchar(128)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRANSACTION;
    DECLARE @lock int;
    EXEC @lock=sys.sp_getapplock @Resource='apply_accounts', @LockMode='Exclusive',
        @LockOwner='Transaction', @LockTimeout=30000;
    IF @lock < 0 THROW 51011, 'Account load lock unavailable', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.completed WHERE batch=@batch)
       AND EXISTS (SELECT 1 FROM dbo.account_stage WHERE run_id=@run_id)
    BEGIN
        IF EXISTS (SELECT 1 FROM dbo.account_stage WHERE run_id=@run_id AND
            (version_number<0 OR LOWER(COALESCE(delete_flag,'')) NOT IN ('','true','false')
             OR (LOWER(COALESCE(delete_flag,''))<>'true' AND NULLIF(TRIM(account_name),'') IS NULL)))
            THROW 51010, 'Invalid account change', 1;

        SELECT DISTINCT account_id, version_number,
            CASE WHEN LOWER(delete_flag)='true' THEN NULL ELSE account_name END
                COLLATE Latin1_General_100_BIN2 AS account_name,
            CASE WHEN LOWER(delete_flag)='true' THEN 1 ELSE 0 END AS deleted
        INTO #changes FROM dbo.account_stage WHERE run_id=@run_id;

        IF EXISTS (SELECT 1 FROM #changes GROUP BY account_id,version_number HAVING COUNT(*)>1)
           OR EXISTS (SELECT 1 FROM #changes c JOIN dbo.account_state s
               ON c.account_id=s.account_id AND c.version_number=s.version_number
               WHERE c.deleted<>s.deleted OR c.account_name<>s.account_name)
            THROW 51012, 'Conflicting account versions', 1;

        SELECT *, ROW_NUMBER() OVER (PARTITION BY account_id ORDER BY version_number DESC) AS rn
        INTO #ranked FROM #changes;
        UPDATE s SET account_name=c.account_name, version_number=c.version_number, deleted=c.deleted
        FROM dbo.account_state s JOIN #ranked c ON c.account_id=s.account_id
        WHERE c.rn=1 AND c.version_number>s.version_number;
        INSERT dbo.account_state(account_id,account_name,version_number,deleted)
        SELECT account_id,account_name,version_number,deleted FROM #ranked c
        WHERE rn=1 AND NOT EXISTS (SELECT 1 FROM dbo.account_state s WHERE s.account_id=c.account_id);
        INSERT dbo.completed(batch,run_id) VALUES (@batch,@run_id);
    END;
    DELETE FROM dbo.account_stage WHERE run_id=@run_id;
    COMMIT;
END;
