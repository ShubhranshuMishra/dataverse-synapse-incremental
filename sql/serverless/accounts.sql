-- Run in a user database on the serverless endpoint. Replace the two identifiers in LOCATION.
CREATE EXTERNAL DATA SOURCE changes
WITH (LOCATION='https://STORAGE.dfs.core.windows.net/CONTAINER');
GO
CREATE VIEW dbo.account_changes AS
SELECT src.filepath(1) AS batch, src.account_id, src.account_name,
       src.version_number, src.delete_flag
FROM OPENROWSET(
    BULK '*/account/*.csv', DATA_SOURCE='changes',
    FORMAT='CSV', PARSER_VERSION='2.0', CODEPAGE='65001'
) WITH (
    account_id varchar(64) 1,
    account_name varchar(800) COLLATE Latin1_General_100_BIN2_UTF8 2,
    version_number bigint 3,
    delete_flag varchar(8) 4
) AS src;
