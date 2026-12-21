#!/bin/bash
# ==============================================================================
# Script:      backup-zabbix-db.sh
# Description: Automated nightly MariaDB dump for Zabbix 8.0 LTS on ZBX-01.
#              Uses local root unix_socket authentication (no plaintext secrets),
#              compresses the SQL dump with gzip, and enforces 7-day retention.
# Schedule:    Daily at 02:00 AM via root crontab:
#              0 2 * * * /usr/local/bin/backup-zabbix-db.sh
# ==============================================================================

BACKUP_DIR="/var/backups/zabbix"
DATE=$(date +"%Y-%m-%d_%H-%M")
FILE="$BACKUP_DIR/zabbix_db_$DATE.sql.gz"

# Ensure backup directory exists
mkdir -p "$BACKUP_DIR"

# Dump and compress the Zabbix MariaDB database without locking tables
mysqldump --single-transaction zabbix | gzip > "$FILE"

# Remove backups older than 7 days to prevent disk exhaustion
find "$BACKUP_DIR" -type f -name "*.sql.gz" -mtime +7 -delete
