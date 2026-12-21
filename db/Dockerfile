FROM postgres:17.12-alpine
# Use the distribution build of gosu with the maintained Go runtime.
RUN apk upgrade --no-cache && apk add --no-cache gosu \
    && test -x /usr/bin/gosu && rm /usr/local/bin/gosu && gosu --version
