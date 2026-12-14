FROM python:3.12-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 OG_ENV=production DATA_DIR=/data DASHBOARD_DIR=/app/dashboard
WORKDIR /app/server
COPY server/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt && useradd --system --uid 10001 og && mkdir /data && chown og /data
COPY server/ /app/server/
COPY dashboard/ /app/dashboard/
RUN rm -rf /app/server/tests /app/dashboard/tests
USER og
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s CMD python -c "import urllib.request;urllib.request.urlopen('http://127.0.0.1:8000/api/health')"
CMD ["sh", "-c", "alembic upgrade head && exec uvicorn app.main:app --host 0.0.0.0 --port 8000 --workers 1 --proxy-headers --forwarded-allow-ips='*'"]
