FROM nginx:1.28-alpine
ARG WEB_PORT
ENV WEB_PORT=${WEB_PORT}
COPY conf/nginx.conf /etc/nginx/nginx.conf
COPY conf/default.conf.template /etc/nginx/templates/default.conf.template
COPY web/ /usr/share/nginx/html/
RUN chown -R nginx:nginx /etc/nginx/conf.d /usr/share/nginx/html \
    && rm -f /etc/nginx/conf.d/default.conf
USER nginx
EXPOSE ${WEB_PORT}
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
    CMD wget -q -O /dev/null "http://127.0.0.1:${WEB_PORT}/healthz" || exit 1
CMD ["nginx", "-g", "daemon off;"]
