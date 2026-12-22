# Oracle Data Pump Automated Backup & Remote Transfer

A Bash-based automation script for managing Oracle Data Pump (`expdp`) exports, supporting hourly, daily, and weekly backup strategies, encrypted dump files, execution logging, backup retention, TAR archiving, and remote transfer over SCP or SFTP.

Designed for Oracle Database 19c environments, this script provides a practical framework for automating database export operations and transferring backup files to a remote repository.

## Features

- Three Backup Modes
  - Hourly: Full Data Pump export.
  - Daily: Data-only export.
  - Weekly: Metadata-only export.

- Oracle Data Pump
  - Supports multiple parameter files (`.par`).
  - Parallel export execution.
  - Compression using `COMPRESSION=ALL`.
  - AES256 encryption.
  - Excludes optimizer statistics.
  - Supports XML CLOB data options.
  - Disables RAC cluster-wide execution using `CLUSTER=N`.

- Automation & Logging
  - Individual log file for each export operation.
  - Error tracking and failed parameter file reporting.
  - Continues processing remaining parameter files when an export fails.
  - Reports total execution time.

- Backup Management
  - Date-based backup directory structure.
  - TAR archive creation for hourly and daily backups.
  - Configurable backup retention.
  - Automatic removal of expired backup directories and TAR files.

- Remote Backup Transfer
  - SCP and SFTP support.
  - Automatic retry mechanism.
  - Configurable connection timeout and transfer timeout for SCP.
  - Remote repository configuration.

## Architecture

The backup workflow consists of the following stages:

1. Read backup mode and configuration.
2. Discover Data Pump parameter files.
3. Execute `expdp` for each parameter file.
4. Encrypt exported dump files using AES256.
5. Generate individual execution logs.
6. Check export execution status.
7. Organize dump and log files into date-based directories.
8. Create TAR archives for hourly and daily backups.
9. Transfer archives to the remote backup server.
10. Apply local backup retention policies.

## Backup Modes

| Option | Backup Type | Export Content | Retention |
|---|---|---|---|
| `-h` | Hourly | Full export | 2 days |
| `-d` | Daily | Data only | 2 days |
| `-w` | Weekly | Metadata only | 30 days |

### 1. Hourly Backup

```bash
./oracle_expdp_backup.sh -h
```

- Performs a full export.
- Uses the `PUMP_HOUR` Oracle DIRECTORY object.
- Creates a timestamp-based backup directory.
- Generates a TAR archive.
- Transfers the archive to the remote repository.

### 2. Daily Backup

```bash
./oracle_expdp_backup.sh -d
```

- Exports table data only (`CONTENT=DATA_ONLY`).
- Uses the `PUMP_DAILY` DIRECTORY object.
- Creates a daily backup directory.
- Generates a TAR archive.
- Transfers the archive to the remote repository.

### 3. Weekly Backup

```bash
./oracle_expdp_backup.sh -w
```

- Exports metadata only (`CONTENT=METADATA_ONLY`).
- Uses the `PUMP_WEEKLY` DIRECTORY object.
- Organizes the generated dump files into a weekly backup directory.
- Applies the configured local retention policy.

Note: In the current implementation, weekly backups are not TAR-archived or transferred to the remote server.

## Prerequisites

### Software Requirements

- Oracle Database 19c
- Oracle Data Pump (`expdp`)
- Bash shell
- GNU/Linux operating system
- `tar`
- `find`
- `scp` and/or `sftp`
- `timeout` utility (for SCP transfers)

### Oracle Database Configuration

Create the required Oracle DIRECTORY objects:

```sql
CREATE OR REPLACE DIRECTORY PUMP_DAILY
AS '/home/oracle/hamed/EXP_DAILY/';

CREATE OR REPLACE DIRECTORY PUMP_WEEKLY
AS '/home/oracle/hamed/EXP_WEEKLY/';

CREATE OR REPLACE DIRECTORY PUMP_HOUR
AS '/home/oracle/hamed/EXP_HOUR/';
```

Grant the required privileges to the Data Pump user:

```sql
GRANT READ, WRITE ON DIRECTORY PUMP_DAILY TO EXPUSER;

GRANT READ, WRITE ON DIRECTORY PUMP_WEEKLY TO EXPUSER;

GRANT READ, WRITE ON DIRECTORY PUMP_HOUR TO EXPUSER;
```

The OS directories must exist and be writable by the Oracle software owner.

Important: The Oracle DIRECTORY paths must match the corresponding backup root directories configured in the script because the script expects the generated dump files to be available there.

## Configuration

Update the configuration variables at the beginning of the script according to your environment.

### Oracle Environment

```bash
export ORACLE_BASE=/u01/app/oracle
export ORACLE_HOME=$ORACLE_BASE/product/19c/db
export ORACLE_SID=ORCL19C2

export PATH=$ORACLE_HOME/bin:/usr/sbin:/usr/bin:$PATH
export LD_LIBRARY_PATH=$ORACLE_HOME/lib

export NLS_LANG=AMERICAN_AMERICA.AR8MSWIN1256
```

### Backup Configuration

```bash
export CUSTALIAS=BBB

export ENCRYPTION_PASSWORD='CHANGE_ME'

```

`CUSTALIAS` identifies the customer or database environment in the generated backup directory names.

Security: Never commit encryption passwords or database credentials to GitHub. Use a protected configuration file or a secure secret-management mechanism.

### Remote Repository Configuration

```bash
export FTPREPUSER=hamed
export FTPREPIP="192.168.238.18"
export FTPREPDIR="/home/hamed/DATAPUMP/"

export PROTOCOL=sftp
```

Supported transfer protocols:

```bash
PROTOCOL=scp
```

or

```bash
PROTOCOL=sftp
```

Configure SSH key-based authentication before running the script.

## Parameter Files

The script automatically discovers all `.par` files inside the backup root directory.

Example:

```text
EXP_HOUR/
├── database1.par
├── database2.par
└── database3.par
```

Each parameter file defines the objects and schemas to be exported.

Example parameter file:

```text
SCHEMAS=HR
DUMPFILE=HR_%U.dmp
LOGFILE=HR_export.log
```

Another example:

```text
TABLES=HR.EMPLOYEES,HR.DEPARTMENTS
DUMPFILE=HR_TABLES_%U.dmp
LOGFILE=HR_TABLES_export.log
```

Parameter files should be prepared according to Oracle Data Pump syntax and the selected backup strategy.

## Execution

Make the script executable:

```bash
chmod +x oracle_expdp_backup.sh
```

Run the desired backup mode:

```bash
# Hourly full export
./oracle_expdp_backup.sh -h

# Daily data-only export
./oracle_expdp_backup.sh -d

# Weekly metadata-only export
./oracle_expdp_backup.sh -w
```

## Logging

Execution logs are generated separately for each parameter file.

Example directory structure:

```text
EXP_DAILY/
├── database1.par
├── database2.par
├── log/
│   ├── database1_20261222_010000.log
│   ├── database2_20261222_010000.log
│   └── error/
│       └── error_EXP_20261222.log
```

The error log contains the names of parameter files whose exports failed.

The script continues processing other parameter files and prevents backup file movement when any export fails.

## Backup Directory Structure

An example resulting directory structure:

```text
/home/oracle/hamed/
│
├── BBB-20261222/
│   ├── 2026-12-22_01/
│   │   ├── database1.dmp
│   │   └── database1.log
│   │
│   └── 2026-12-22_02/
│       ├── database2.dmp
│       └── database2.log
│
├── BBB-20261222-HOURLY-2026-12-22_01-00.tar
│
└── BBB-20261222-DAILY-2026-12-22_01-00.tar
```

The exact directory structure depends on the selected backup mode and execution timestamp.

## Retention Policy

The current retention settings are:

```bash
# Hourly
RETENTION=2

# Daily
RETENTION=2

# Weekly
RETENTION=30
```

Expired backup directories and TAR archives are removed automatically based on their modification time.

Adjust retention values according to your storage capacity and recovery requirements.

## Operational Considerations

Before deploying this script in a production environment, consider the following:

1. Encryption Password Management: Store encryption passwords securely and maintain access to them for future import and recovery operations.
2. SSH Authentication: Configure SSH key-based authentication and verify remote directory permissions.
3. Backup Validation: Regularly validate dump files using Data Pump import tests.
4. Monitoring: Integrate execution logs and error reports with your monitoring platform.
5. Storage Capacity: Monitor available filesystem and remote repository capacity.
6. Recovery Testing: Perform periodic recovery tests to verify backup usability.

## Limitations of the Current Version

- Weekly backups are not transferred remotely.
- The script does not perform automatic Data Pump import or recovery.
- Retention is based on filesystem modification time.
- Export operations are executed sequentially, although each individual export can use parallel workers.
- Backup integrity and successful remote file transfer should be monitored independently.

## Author

Hamed Esmaeili

Oracle Specialist | Oracle Consultant

[LinkedIn Profile](https://www.linkedin.com/in/hamedesmaeili/)

---

*Oracle Database Administration | Data Pump | Backup Automation | Linux | Bash Scripting*