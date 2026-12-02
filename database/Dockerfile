# syntax=docker/dockerfile:1
FROM mysql:8.4

# Install the project schema without the demo accounts or destructive DROP statements.
RUN --mount=type=bind,source=db_tracking_sales.sql,target=/tmp/tracking.sql \
    grep -q '^-- BEGIN DEMO USERS' /tmp/tracking.sql \
    && sed -e '/^-- BEGIN DEMO USERS/,$d' -e '/^DROP TABLE IF EXISTS /d' \
        /tmp/tracking.sql > /docker-entrypoint-initdb.d/01-schema.sql \
    && printf '\nSET FOREIGN_KEY_CHECKS = 1;\n' >> /docker-entrypoint-initdb.d/01-schema.sql
