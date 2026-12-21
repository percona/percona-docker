#!/bin/bash

# Copyright 2017 - 2023 Crunchy Data Solutions, Inc.
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
# http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

#
# start the upgrade job
#
# the service looks for the following env vars to be set by
# the cpm-admin that provisioned us
#
# /pgolddata is a volume that gets mapped into this container
# /pgnewdata is a volume that gets mapped into this container
# $OLD_VERSION (e.g. 16)
# $NEW_VERSION (e.g. 17)
#

CRUNCHY_DIR=${CRUNCHY_DIR:-'/opt/crunchy'}
source "${CRUNCHY_DIR}/bin/common_lib.sh"
enable_debugging

function trap_sigterm() {
    echo_warn "Signal trap triggered, beginning shutdown.." >> $PGDATA/trap.output
    echo_warn "Signal trap triggered, beginning shutdown.."
    kill -SIGINT `head -1 $PGDATA/postmaster.pid` >> $PGDATA/trap.output
}

trap 'trap_sigterm' SIGINT SIGTERM

env_check_err "OLD_VERSION"
env_check_err "NEW_VERSION"
env_check_err "OLD_DATABASE_NAME"
env_check_err "NEW_DATABASE_NAME"

export PGDATAOLD=/pgolddata/${OLD_DATABASE_NAME?}
dir_check_err "${PGDATAOLD?}"

export PGDATANEW=/pgnewdata/${NEW_DATABASE_NAME?}
mkdir -p ${PGDATANEW?}
dir_check_err "${PGDATANEW?}"

# Set the postgres binary to match the NEW_VERSION

  case $NEW_VERSION in
"19")
    echo_info "Setting PGBINNEW to ${NEW_VERSION}."
    export PGBINNEW=/usr/pgsql-19/bin
    export LD_LIBRARY_PATH=/usr/pgsql-19/lib
    ;;
"18")
    echo_info "Setting PGBINNEW to ${NEW_VERSION}."
    export PGBINNEW=/usr/pgsql-18/bin
    export LD_LIBRARY_PATH=/usr/pgsql-18/lib
    ;;
"17")
    echo_info "Setting PGBINNEW to ${NEW_VERSION}."
    export PGBINNEW=/usr/pgsql-17/bin
    export LD_LIBRARY_PATH=/usr/pgsql-17/lib
    ;;
"16")
    echo_info "Setting PGBINNEW to ${NEW_VERSION}."
    export PGBINNEW=/usr/pgsql-16/bin
    export LD_LIBRARY_PATH=/usr/pgsql-16/lib
    ;;
"15")
    echo_info "Setting PGBINNEW to ${NEW_VERSION}."
    export PGBINNEW=/usr/pgsql-15/bin
    export LD_LIBRARY_PATH=/usr/pgsql-15/lib
    ;;
"14")
    echo_info "Setting PGBINNEW to ${NEW_VERSION}."
    export PGBINNEW=/usr/pgsql-14/bin
    export LD_LIBRARY_PATH=/usr/pgsql-14/lib
    ;;
"13")
    echo_info "Setting PGBINNEW to ${NEW_VERSION}."
    export PGBINNEW=/usr/pgsql-13/bin
    export LD_LIBRARY_PATH=/usr/pgsql-13/lib
    ;;
*)
    echo_info "Unsupported NEW_VERSION of ${NEW_VERSION}."
    exit 2
    ;;
esac
case $OLD_VERSION in
"18")
    echo_info "Setting PGBINOLD to ${OLD_VERSION}."
    export PGBINOLD=/usr/pgsql-18/bin
    ;;
"17")
    echo_info "Setting PGBINOLD to ${OLD_VERSION}."
    export PGBINOLD=/usr/pgsql-17/bin
    ;;
"16")
    echo_info "Setting PGBINOLD to ${OLD_VERSION}."
    export PGBINOLD=/usr/pgsql-16/bin
    ;;
"15")
    echo_info "Setting PGBINOLD to ${OLD_VERSION}."
    export PGBINOLD=/usr/pgsql-15/bin
    ;;
"14")
    echo_info "Setting PGBINOLD to ${OLD_VERSION}."
    export PGBINOLD=/usr/pgsql-14/bin
    ;;
"13")
    echo_info "Setting PGBINOLD to ${OLD_VERSION}."
    export PGBINOLD=/usr/pgsql-13/bin
    ;;
"12")
    echo_info "Setting PGBINOLD to ${OLD_VERSION}."
    export PGBINOLD=/usr/pgsql-12/bin
    ;;
*)
    echo_info "Unsupported OLD_VERSION of ${OLD_VERSION}."
    exit 2
    ;;
esac

export PATH="${CRUNCHY_DIR}/bin:${PGBINNEW?}:$PATH"

# Create a clean new data directory
options=" "
if [[ -v PG_LOCALE ]]; then
    options+=" --locale="$PG_LOCALE
fi

if [[ -v XLOGDIR ]]; then
    if [ -d "$XLOGDIR" ]; then
        options+=" --X "$XLOGDIR
    else
        echo_info "XLOGDIR not found. Using default pg_wal directory.."
    fi
fi

# Auto-detect the old cluster's checksum setting
old_checksums=$(${PGBINOLD?}/pg_controldata ${PGDATAOLD?} | grep "Data page checksum" | awk '{print $NF}')
if [[ "$old_checksums" == "1" ]]; then
    echo_info "Old cluster has data checksums enabled, enabling on new cluster."
    options+=" --data-checksums"
else
    echo_info "Old cluster does not have data checksums, disabling on new cluster."
    options+=" --no-data-checksums"
fi

echo_info "Using the ${options} flags for initdb.."
${PGBINNEW?}/initdb -D ${PGDATANEW?} $options

# Get the old config files and use those in the new database
cp ${PGDATAOLD?}/postgresql.conf ${PGDATANEW?}
cp ${PGDATAOLD?}/pg_hba.conf ${PGDATANEW?}

# Remove the old postmaster.pid
echo_info "Cleaning up the old postmaster.pid file.."
rm -f ${PGDATAOLD?}/postmaster.pid

# changing to /tmp is necessary since pg_upgrade has to have write access
cd /tmp

# pg_upgrade expects the old pgdata directory to have u=rwx (0700) permissions
chmod 0700 ${PGDATAOLD?}

${PGBINNEW?}/pg_upgrade
rc=$?
if (( $rc ==  0 )); then
    echo_info "Upgrade has completed."
else
    echo_err "Problem with upgrade. rc=${rc}"
fi

exit $rc
