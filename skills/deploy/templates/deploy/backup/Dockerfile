# Nightly backups: pg_dump of the same major version as the database, encryption, off-site copy.
FROM postgres:17-alpine
RUN apk add --no-cache openssl rclone curl
COPY backup.sh /usr/local/bin/backup
RUN chmod 755 /usr/local/bin/backup
ENTRYPOINT ["backup"]
CMD ["nightly"]
