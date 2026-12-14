FROM alpine AS build

WORKDIR /opt

RUN apk add --no-cache curl jq ca-certificates unzip && \
    # 1. Install zapret2 (bol-van/zapret2)
    RELEASE_URL=$(curl -fsSL https://api.github.com/repos/bol-van/zapret2/releases/latest | \
      jq -r '.assets[] | select(.name | test("^zapret2-v[0-9.]+\\.zip$")) | .browser_download_url') && \
    FILE_NAME=$(basename "$RELEASE_URL") && \
    curl -fsSL "$RELEASE_URL" -o "$FILE_NAME" && \
    unzip -q "$FILE_NAME" && \
    EXTRACTED_DIR=$(unzip -l "$FILE_NAME" | awk '{print $4}' | grep '/$' | head -n 1 | cut -d/ -f1) && \
    rm -f "$FILE_NAME" && \
    mv "$EXTRACTED_DIR" zapret2 && \
    cd zapret2 && \
    chmod +x *.sh && \
    ./install_bin.sh && \
    BIN_DIR="/opt/zapret2/binaries" && \
    LINK="/opt/zapret2/nfq2/nfqws2" && \
    TARGET=$(readlink "$LINK") && \
    KEEP_DIR=$(basename "$(dirname "$TARGET")") && \
    echo "Keeping binaries directory: $KEEP_DIR" && \
    cd "$BIN_DIR" && \
    for dir in *; do \
        [ "$dir" = "$KEEP_DIR" ] && continue; \
        [ -d "$dir" ] || continue; \
        rm -rf "$dir"; \
    done && \
    mkdir -p /build/opt /build/www/nfqws-ui /build/usr/share/nfqws-ui /build/etc/nfqws2.default /build/etc/init.d && \
    mv /opt/zapret2 /build/opt/zapret2 && \
    # 2. Fetch zemidala/nfqws2-ui (latest release tarball)
    UI_TAG=$(curl -fsSL https://api.github.com/repos/zemidala/nfqws2-ui/releases/latest | jq -r '.tag_name') && \
    echo "Fetching nfqws2-ui $UI_TAG" && \
    curl -fsSL "https://github.com/zemidala/nfqws2-ui/archive/refs/tags/${UI_TAG}.tar.gz" -o /tmp/ui.tar.gz && \
    mkdir -p /tmp/ui && tar -xzf /tmp/ui.tar.gz -C /tmp/ui --strip-components=1 && \
    cp -a /tmp/ui/src/www/. /build/www/nfqws-ui/ && \
    sed -i '/--fastpath-workaround=auto/d' /build/www/nfqws-ui/lib/adapt.php && \
    cp /tmp/ui/src/lua/nfqws-ui.lua /build/usr/share/nfqws-ui/nfqws-ui.lua && \
    rm -rf /tmp/ui /tmp/ui.tar.gz && \
    # 3. Fetch default nfqws2.conf, lists and blobs from nfqws/nfqws2-keenetic
    curl -fsSL "https://github.com/nfqws/nfqws2-keenetic/archive/refs/heads/master.tar.gz" -o /tmp/nk.tar.gz && \
    mkdir -p /tmp/nk && tar -xzf /tmp/nk.tar.gz -C /tmp/nk --strip-components=1 && \
    cp -a /tmp/nk/etc/nfqws2/. /build/etc/nfqws2.default/ && \
    sed -i \
      -e 's|/opt/etc/nfqws2|/etc/nfqws2|g' \
      -e 's|/opt/var/log|/var/log|g' \
      -e 's|^ISP_INTERFACE=.*|ISP_INTERFACE="eth0"|' \
      -e 's|^IPV6_ENABLED=.*|IPV6_ENABLED=0|' \
      -e 's|--fastpath-workaround=[^" ]*||g' \
      -e '/^[[:space:]]\+#/d' \
      -e 's|\(blob=0x00000000[^ ]*\):tls_mod=[^: ]*|\1|g' \
      /build/etc/nfqws2.default/nfqws2.conf && \
    rm -rf /tmp/nk /tmp/nk.tar.gz

COPY entrypoint.sh /build/entrypoint.sh
COPY nfqws2-keenetic /build/etc/init.d/nfqws2-keenetic

FROM alpine

ARG TARGETPLATFORM

COPY --from=build /build/ /

RUN case "$TARGETPLATFORM" in \
        linux/arm64 | linux/amd64) \
            apk add --no-cache \
                nftables \
                iptables \
                iproute2-minimal \
                lighttpd \
                php83-cgi \
                php83-session \
                php83-curl \
                netcat-openbsd \
                curl \
                nano \
                tzdata \
                ca-certificates \
                tini && \
            ln -sf /usr/bin/php-cgi83 /usr/bin/php-cgi && \
            ln -sf /opt/zapret2/nfq2/nfqws2 /usr/bin/nfqws2 && \
            chmod +x /entrypoint.sh /etc/init.d/nfqws2-keenetic && \
            rm -rf /var/cache/apk/* /var/log/apk.log ;; \
        *) echo "Unsupported platform: $TARGETPLATFORM" && exit 1 ;; \
    esac

EXPOSE 8090

ENTRYPOINT ["tini", "--", "/entrypoint.sh"]
