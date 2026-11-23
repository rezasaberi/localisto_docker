FROM nginx:alpine

RUN apk add --no-cache openssl

COPY entrypoint.sh /usr/local/bin/localisto-nginx-entrypoint
RUN sed -i 's/\r$//' /usr/local/bin/localisto-nginx-entrypoint \
    && chmod +x /usr/local/bin/localisto-nginx-entrypoint

ENTRYPOINT ["/usr/local/bin/localisto-nginx-entrypoint"]
CMD ["nginx", "-g", "daemon off;"]
