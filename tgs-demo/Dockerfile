FROM registry.access.redhat.com/ubi9/python-312:latest
WORKDIR /opt/app-root/demo
COPY --chown=1001:0 server.py ./server.py
COPY --chown=1001:0 web/ ./web/
ENV PORT=8080 PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
USER 1001
EXPOSE 8080
CMD ["python3", "/opt/app-root/demo/server.py"]
