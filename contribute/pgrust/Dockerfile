# pgrust image for the operator: the stock pgrust image plus the PostgreSQL 18
# tools it lacks (pg_ctl, pg_controldata, pg_rewind, ...), taken from the
# official image. pgrust's pg_control and WAL formats are PostgreSQL 18 compatible.
ARG PGRUST_IMAGE=malisper/pgrust:v0.4-beta
FROM postgres:18-bookworm AS pgtools

FROM ${PGRUST_IMAGE}
RUN mkdir -p /opt/cnpg-pg/bin
COPY --from=pgtools /usr/lib/postgresql/18/bin/pg_ctl \
     /usr/lib/postgresql/18/bin/pg_controldata \
     /usr/lib/postgresql/18/bin/pg_rewind \
     /usr/lib/postgresql/18/bin/pg_resetwal \
     /usr/lib/postgresql/18/bin/pg_waldump \
     /usr/lib/postgresql/18/bin/pg_archivecleanup \
     /opt/cnpg-pg/bin/
COPY postgres-wrapper.sh /opt/cnpg-pg/bin/postgres
# The operator runs PostgreSQL as uid/gid 26
RUN chmod 0755 /opt/cnpg-pg/bin/* \
 && sed -i 's/^postgres:x:999:999/postgres:x:26:26/' /etc/passwd \
 && sed -i 's/^postgres:x:999:/postgres:x:26:/' /etc/group \
 && mkdir -p /var/run/postgresql && chown 26:26 /var/run/postgresql
ENV PATH=/opt/cnpg-pg/bin:/usr/lib/postgresql/18/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
USER 26
