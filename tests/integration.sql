-- Run only against an empty disposable Azure SQL database after setup.sql.
IF EXISTS (SELECT 1 FROM dbo.account_state) OR EXISTS (SELECT 1 FROM dbo.completed)
    THROW 51000, 'Use an empty test database', 1;
DECLARE @r uniqueidentifier = NEWID(), @a uniqueidentifier = NEWID(),
        @b uniqueidentifier = NEWID(), @c uniqueidentifier = NEWID();
INSERT dbo.account_stage VALUES (@r,@a,'A',10,'false'),(@r,@b,'B',11,'false');
EXEC dbo.apply_accounts @r,'first';
SET @r = NEWID();
INSERT dbo.account_stage VALUES (@r,@a,'Updated',12,'false'),(@r,@b,NULL,13,'true'),(@r,@c,'C',14,'false');
EXEC dbo.apply_accounts @r,'second';
EXEC dbo.apply_accounts @r,'second';
SET @r = NEWID();
INSERT dbo.account_stage VALUES (@r,@b,'B',11,'false'),(@r,@a,'A',10,'false');
EXEC dbo.apply_accounts @r,'late';
IF (SELECT COUNT(*) FROM dbo.current_accounts) <> 2
   OR NOT EXISTS (SELECT 1 FROM dbo.current_accounts WHERE account_id=@a AND account_name='Updated')
   OR NOT EXISTS (SELECT 1 FROM dbo.current_accounts WHERE account_id=@c)
    THROW 51001, 'Unexpected state after replay', 1;
SET @r = NEWID();
INSERT dbo.account_stage VALUES (@r,@a,'Retry',15,'false'),(@r,@b,'Bad',-1,'false');
BEGIN TRY
    EXEC dbo.apply_accounts @r,'retry';
    THROW 51002, 'Invalid version accepted', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51010 THROW;
END CATCH;
IF EXISTS (SELECT 1 FROM dbo.completed WHERE batch='retry')
   OR EXISTS (SELECT 1 FROM dbo.account_state WHERE version_number=15)
    THROW 51003, 'Failed batch leaked changes', 1;
DELETE FROM dbo.account_stage WHERE run_id=@r AND version_number=-1;
EXEC dbo.apply_accounts @r,'retry';
IF NOT EXISTS (SELECT 1 FROM dbo.current_accounts WHERE account_name='Retry')
    THROW 51004, 'Retry failed', 1;
PRINT 'Account integration checks passed';
