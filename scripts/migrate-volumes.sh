#!/bin/bash
# ============================================================================
# Migrate Docker-Managed Volumes to External Bind Mounts (NFS/SMB/Local)
# ============================================================================
#
# This script helps migrate persistent data from Docker-managed volumes
# to external storage (NFS, SMB, or local bind mounts).
#
# Usage:
#   ./scripts/migrate-volumes.sh --strategy nfs --source am-pipeline-prod-data
#   ./scripts/migrate-volumes.sh --strategy local-bind --target /mnt/archivematica/pipeline
#
# Supported strategies:
#   - nfs:         Mount from NFS server
#   - smb:         Mount from SMB/CIFS share (Windows, Samba)
#   - local-bind:  Bind mount to local directory
#

set -e

# Configuration
STRATEGY=""
SOURCE_VOLUME=""
TARGET_PATH=""
SOURCE_CONTAINER="am-mysql-prod"  # Temporary container to copy data

usage() {
    cat <<EOF
Usage: $0 [OPTIONS]

Migration strategies for Archivematica persistent volumes

Options:
  --strategy STRATEGY      Volume strategy: nfs, smb, local-bind
  --source VOLUME         Source Docker volume name
  --target PATH           Target mount path or NFS/SMB share
  --help                  Show this message

Examples:
  # Migrate pipeline data to local bind mount
  $0 --strategy local-bind --source am-pipeline-prod-data --target /data/pipeline
  
  # Migrate storage locations to NFS
  $0 --strategy nfs --source am-storage-locations-prod-data --target /mnt/nas/storage

  # Migrate to SMB share (Windows/WSL2)
  $0 --strategy smb --source am-pipeline-prod-data --target /mnt/z/archivematica/pipeline

EOF
}

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --strategy)
            STRATEGY="$2"
            shift 2
            ;;
        --source)
            SOURCE_VOLUME="$2"
            shift 2
            ;;
        --target)
            TARGET_PATH="$2"
            shift 2
            ;;
        --help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1"
            usage
            exit 1
            ;;
    esac
done

# Validate inputs
if [ -z "$STRATEGY" ] || [ -z "$SOURCE_VOLUME" ] || [ -z "$TARGET_PATH" ]; then
    echo "Error: Missing required arguments"
    usage
    exit 1
fi

echo "=========================================="
echo "Volume Migration Tool"
echo "=========================================="
echo "Strategy:       $STRATEGY"
echo "Source volume:  $SOURCE_VOLUME"
echo "Target path:    $TARGET_PATH"
echo ""

# Check if source volume exists
if ! docker volume ls | grep -q "$SOURCE_VOLUME"; then
    echo "Error: Source volume '$SOURCE_VOLUME' not found"
    exit 1
fi

# Strategy-specific validation
case $STRATEGY in
    local-bind)
        if ! mkdir -p "$TARGET_PATH" 2>/dev/null; then
            echo "Error: Cannot create target directory: $TARGET_PATH"
            echo "Ensure the parent directories exist and you have write permission"
            exit 1
        fi
        ;;
    nfs)
        # Check if NFS path is accessible (basic check)
        if ! mount | grep -q "$TARGET_PATH"; then
            echo "Warning: NFS path '$TARGET_PATH' doesn't appear to be mounted"
            echo "Ensure it's mounted before running this script:"
            echo "  sudo mount -t nfs <server>:<path> $TARGET_PATH"
            exit 1
        fi
        ;;
    smb)
        if ! mount | grep -q "$TARGET_PATH"; then
            echo "Warning: SMB path '$TARGET_PATH' doesn't appear to be mounted"
            echo "Ensure it's mounted before running this script (WSL2):"
            echo "  In PowerShell: net use Z: \\\\server\\share"
            echo "  Then in WSL: mkdir -p $TARGET_PATH"
            exit 1
        fi
        ;;
    *)
        echo "Error: Unknown strategy '$STRATEGY'"
        exit 1
        ;;
esac

# Confirm before proceeding
read -p "Proceed with migration? (y/N) " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "Aborted."
    exit 0
fi

echo ""
echo "Starting migration..."
echo ""

# Create temporary container with access to the source volume
TEMP_CONTAINER="migration-temp-$(date +%s)"

# Copy data from Docker volume to target
echo "1. Creating temporary container to access volume..."
docker run --rm \
    -v "$SOURCE_VOLUME:/source" \
    -v "$TARGET_PATH:/target" \
    --name "$TEMP_CONTAINER" \
    alpine:latest \
    sh -c "
        echo 'Copying data from volume to target...'
        cp -rv /source/* /target/ 2>/dev/null || true
        if [ \$(ls -1A /target | wc -l) -eq 0 ]; then
            echo 'Error: No data copied!'
            exit 1
        fi
        echo 'Data copied successfully'
    "

if [ $? -ne 0 ]; then
    echo "Error: Failed to copy data"
    exit 1
fi

echo "2. Verifying copied data..."
if [ -d "$TARGET_PATH" ] && [ "$(ls -1A "$TARGET_PATH" | wc -l)" -gt 0 ]; then
    echo "✓ Data verified at target location"
else
    echo "Error: Data verification failed"
    exit 1
fi

echo ""
echo "=========================================="
echo "✓ Migration completed successfully!"
echo "=========================================="
echo ""
echo "Next steps:"
echo ""
echo "1. Update .env file:"
if [ "$STRATEGY" = "local-bind" ]; then
    echo "   Set: AM_PIPELINE_DATA_PATH=$TARGET_PATH (or appropriate variable)"
elif [ "$STRATEGY" = "nfs" ]; then
    echo "   Set: STORAGE_STRATEGY=nfs"
    echo "   Set: AM_PIPELINE_DATA_PATH_NFS=$TARGET_PATH"
elif [ "$STRATEGY" = "smb" ]; then
    echo "   Set: STORAGE_STRATEGY=smb"
    echo "   Set: AM_PIPELINE_DATA_PATH_SMB=$TARGET_PATH"
fi
echo ""
echo "2. In docker-compose.yml, update the volume definition:"
echo "   Uncomment 'external: true' for am_pipeline_data volume"
echo ""
echo "3. Restart containers:"
echo "   docker compose down"
echo "   docker compose up -d"
echo ""
echo "4. Verify everything works, then remove old volume:"
echo "   docker volume rm $SOURCE_VOLUME"
echo ""

