FROM postgis/postgis:14-3.7

RUN apt-get update \
    && apt-get install -y --no-install-recommends postgresql-14-rum \
    && rm -rf /var/lib/apt/lists/*

COPY schema.sql /docker-entrypoint-initdb.d/01_schema.sql
