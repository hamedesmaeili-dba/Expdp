#!/usr/bin/env bash

export ORACLE_BASE=/u01/app/oracle
export ORACLE_HOME=$ORACLE_BASE/product/19c/db
export ORACLE_SID=ORCL19C2
export PATH=$ORACLE_HOME/bin:/usr/sbin:/usr/bin:$PATH
export LD_LIBRARY_PATH=$ORACLE_HOME/lib
#export NLS_LANG=AMERICAN_AMERICA.AL32UTF8
export NLS_LANG=AMERICAN_AMERICA.AR8MSWIN1256
#export TNS_ADMIN=/u01/app/oracle/product/19c/db/network/admin
DIRECTORY=""
CONTENT=""
EXTRA=""
BACKUP_ROOT=""
BACKUP_DIR=""
HOURLY_FOLDER=""
RETENTION=""
export CUSTALIAS=BBB ## Set your customer name for example ABC
export ENCRYPTION_PASSWORD='vQ7!mX2@p'  
export FTPREPUSER=hamed
export FTPREPIP="192.168.238.18"
export FTPREPDIR="/home/hamed/DATAPUMP/"
export PROTOCOL=sftp ## (scp or sftp)

############################################################################################

####  create or replace directory PUMP_DAILY as '/home/oracle/hamed/EXP_DAILY/';
####  create or replace directory PUMP_WEEKLY as '/home/oracle/hamed/EXP_WEEKLY/';
####  create or replace directory PUMP_HOUR as '/home/oracle/hamed/EXP_HOUR/';

### grant read,write on directory PUMP_DAILY to EXPUSER;
### grant read,write on directory PUMP_WEEKLY to EXPUSER;
### grant read,write on directory PUMP_HOUR to EXPUSER;

############################################################################################

clear

CUSTDIR="$CUSTALIAS-$(date '+%Y%m%d')"

set -u              # Treat unset variables as an error and exit 
set -o pipefail     # Fail a pipeline if any command in it fails

skip=0
case "$1" in
    -h)
        TYPE="HOUR"
        DIRECTORY="DIRECTORY=PUMP_HOUR"
        CONTENT=""
        EXTRA="parallel=4 cluster=n compression=all exclude=statistics data_options=xml_clobs"
        BACKUP_ROOT="/home/oracle/hamed/EXP_HOUR"
        BACKUP_DIR="$BACKUP_ROOT/$(date +%F_%H-%M)"
        HOURLY_FOLDER="$(date +%F_%H-%M)"
        RETENTION=2
        ;;

    -d)
        TYPE="DAILY"
        DIRECTORY="DIRECTORY=PUMP_DAILY"
        CONTENT="CONTENT=DATA_ONLY"
        EXTRA="parallel=4 cluster=n compression=all exclude=statistics data_options=xml_clobs"
        BACKUP_ROOT="/home/oracle/hamed/EXP_DAILY"
        BACKUP_DIR="$BACKUP_ROOT/$(date +%F_%H)"
        RETENTION=2
        ;;

    -w)
        TYPE="WEEKLY"
        DIRECTORY="DIRECTORY=PUMP_WEEKLY"
        CONTENT="CONTENT=METADATA_ONLY"
        EXTRA="parallel=4 cluster=n compression=all exclude=statistics data_options=xml_clobs"
        BACKUP_ROOT="/home/oracle/hamed/EXP_WEEKLY"
        BACKUP_DIR="$BACKUP_ROOT/$(date +%F)"
        RETENTION=30
        ;;
        
    *)
      echo "Usage: $0 {-h|-d|-w}"
      exit 1
      ;;

    help)
        echo
        echo "Usage:"
        echo "  $0 -h    Hourly Backup"
        echo "  $0 -d    Daily Backup"
        echo "  $0 -w    Weekly Backup"
        exit 1
        ;;
esac

PARFILE_DIR="$BACKUP_ROOT"
RUN_LOG_DIR="$BACKUP_ROOT/log"
DATE=$(date +%F_%H-%M)


#BLINK='\033[5m'
#GREEN='\033[1;32m'
#NC='\033[0m'
#YELLOW='\033[1;33m'
#BOLD='\033[1m'
#BLUE='\033[1;34m'
#RED='\033[1;31m'

START_ALL=$(date +%s)

mkdir -p "$RUN_LOG_DIR"/error
>$RUN_LOG_DIR/error/error_EXP_"$(date '+%Y%m%d')".log
mkdir -p "$RUN_LOG_DIR"

if [ ! -d "$PARFILE_DIR" ]; then
 echo "Parfile directory does not exist: $PARFILE_DIR"
exit 1
fi

shopt -s nullglob # Expand unmatched file patterns to an empty list instead of a literal pattern

mkdir -p $BACKUP_DIR
cd $BACKUP_ROOT
cd ../
current_dir=`pwd`
mkdir -p $CUSTDIR


parfiles=("$PARFILE_DIR"/*.par)
if [ ${#parfiles[@]} -eq 0 ]; then
 echo "No .par files found in: $PARFILE_DIR"
 exit 0
fi


for parfile in $(printf "%s\n" "${parfiles[@]}" | sort); do
base_name="$(basename "$parfile" .par)"
timestamp="$(date '+%Y%m%d_%H%M%S')"
run_log="$RUN_LOG_DIR/${base_name}_${timestamp}.log"

echo "Starting export: $parfile"|tee -a "$run_log"
echo "Start time: $(date)" |tee -a "$run_log"

printf '\n'| expdp "'/ as sysdba'" "$DIRECTORY" "$CONTENT" "$EXTRA" \
parfile="$parfile" ENCRYPTION=ALL ENCRYPTION_PASSWORD="$ENCRYPTION_PASSWORD" \
ENCRYPTION_ALGORITHM=AES256 >> "$run_log" 2>&1

#expdp hamed/hamed "$DIRECTORY" "$CONTENT" "$EXTRA" \
#parfile="$parfile" ENCRYPTION=ALL ENCRYPTION_PASSWORD="$ENCRYPTION_PASSWORD" \
#ENCRYPTION_ALGORITHM=AES256 >> "$run_log" 2>&1

status=$?

echo "End time: $(date)" |tee -a "$run_log"
echo "Exit status: $status" |tee -a "$run_log"

#if [ $status -ne 0 ]; then
# echo "Export failed for: $parfile"
# echo "See log: $run_log"
# exit "$status"
#fi

if [ $status -ne 0 ]; then
 echo  "Export failed for: $parfile"|tee -a "${run_log}"
 echo "See log: $run_log" |tee -a "$run_log"
 mkdir -p "$RUN_LOG_DIR/error/"
 echo $parfile >> "$RUN_LOG_DIR/error/error_EXP_"$(date '+%Y%m%d')".log"
 echo "Skipping to next parfile..."|tee -a "$run_log"
 echo "-------------------------------------------"
skip=1
 continue
fi

echo "Export completed successfully ${parfile}"
echo "-----------------------------------------------------------"
done

if [ $skip -ne 0 ];then
echo "EXPORTS COMPLETED SUCCESSFULLY WITH SOME ERRORS:( "
echo "List of parfile failed at $RUN_LOG_DIR/error/error_EXP_"$(date '+%Y%m%d')".log"
cat $RUN_LOG_DIR/error/error_EXP_"$(date '+%Y%m%d')".log
echo "All logs at ll -ltrn ${RUN_LOG_DIR}"
else
echo "ALL EXPORTS COMPLETED SUCCESSFULLY:)"
echo "All logs at ll -ltrn ${RUN_LOG_DIR}"
fi


END_ALL=$(date +%s)
ELAPSED=$((END_ALL-START_ALL))
echo "Total runtime: ${ELAPSED} sec"

if [ $skip -ne 0 ]; then
    echo "One or more exports failed. Files will NOT be moved."
    exit 1
fi

mv $PARFILE_DIR/*.dmp $BACKUP_DIR || exit 1
mv $PARFILE_DIR/*.log $BACKUP_DIR || exit 1

mv $BACKUP_DIR $current_dir/$CUSTDIR || exit 1

case "$1" in -h)
cd "$current_dir" || exit 1
if tar -cvf $CUSTDIR-HOURLY-$DATE.tar $CUSTDIR/$HOURLY_FOLDER/*; then
echo "$CUSTDIR-HOURLY-$DATE.tar Created." |tee -a "$run_log"
else
echo "ERROR: Failed to create Hourly TAR file." |tee -a "$run_log"
    exit 1
fi 

MAX_RETRY=5
RETRY=1

while [ $RETRY -le $MAX_RETRY ]
do
    echo "$(date): Attempt $RETRY of $MAX_RETRY" | tee -a "$run_log"
    
if [ $PROTOCOL = scp ]; then 

    timeout 1800 scp \
    -o BatchMode=yes \
    -o ConnectTimeout=5 \
    "$current_dir/$CUSTDIR-HOURLY-$DATE.tar" \
    "$FTPREPUSER@$FTPREPIP:$FTPREPDIR"
        
else
        
sftp -o BatchMode=yes -o ConnectTimeout=10 "$FTPREPUSER@$FTPREPIP" <<EOF
put "$current_dir/$CUSTDIR-HOURLY-$DATE.tar" $FTPREPDIR | tee -a "$run_log"  
bye
EOF
fi

status=$?
if [ "$status" -eq 0 ]; then
        echo "$(date): $CUSTDIR-HOURLY-$DATE.tar copied successfully to FTPREP." | tee -a "$run_log"
        break

    fi


    if [ "$RETRY" -lt "$MAX_RETRY" ]; then
        echo "Attempt $RETRY failed (Exit Code=$status). Retry after 5 seconds..." |tee -a "$run_log"
        sleep 5 #sec for test
        RETRY=$((RETRY+1))
    else
        echo "failed after $MAX_RETRY attempts." |tee -a "$run_log"
        exit "$status"
    fi
done

esac

case "$1" in -d)
cd "$current_dir" || exit 1
if tar -cvf $CUSTDIR-DAILY-$DATE.tar $CUSTDIR/*/*; then
echo "$CUSTDIR-DAILY-$DATE.tar Created." |tee -a "$run_log"
else
echo "ERROR: Failed to create Daily TAR file." |tee -a "$run_log"
    exit 1
fi 

MAX_RETRY=5
RETRY=1

while [ $RETRY -le $MAX_RETRY ]
do
    echo "$(date): Attempt $RETRY of $MAX_RETRY" | tee -a "$run_log"

if [ $PROTOCOL -eq scp ]; then
        timeout 1800 scp \
        -o BatchMode=yes \
        -o ConnectTimeout=5 \
        "$current_dir/$CUSTDIR-DAILY-$DATE.tar" \
        "$FTPREPUSER@$FTPREPIP:$FTPREPDIR"
        
else

sftp -o BatchMode=yes -o ConnectTimeout=10 "$FTPREPUSER@$FTPREPIP" <<EOF
put "$current_dir/$CUSTDIR-DAILY-$DATE.tar" $FTPREPDIR  | tee -a "$run_log"
bye
EOF

fi

    status=$?

    if [ "$status" -eq 0 ]; then
        echo "$(date): $CUSTDIR-DAILY-$DATE.tar copied successfully to FTPREP." | tee -a "$run_log"
        break
    fi
    
      
        if [ "$RETRY" -lt "$MAX_RETRY" ]; then
        echo "Attempt $RETRY failed (Exit Code=$status). Retry after 5 minutes..." |tee -a "$run_log"
        sleep 5 #sec for test
        RETRY=$((RETRY+1))
    else
        echo "failed after $MAX_RETRY attempts." |tee -a "$run_log"
        exit "$status"
    fi
done

esac

# Delete old backup directories
find "$current_dir" \
    -mindepth 1 \
    -maxdepth 1 \
    -type d \
    -mtime +"$RETENTION" \
    -print \
    -exec rm -rf {} +

# Delete old TAR files
find "$current_dir" \
    -maxdepth 1 \
    -type f \
    -name "*.tar" \
    -mtime +"$RETENTION" \
    -print \
    -exec rm -f {} +

rm -f $PARFILE_DIR/export.log
