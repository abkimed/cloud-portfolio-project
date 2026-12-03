# Multi-stage build for minimal image size and high security
FROM mirror.gcr.io/library/python:3.11-slim AS builder

WORKDIR /app

# psycopg2-binary ships pre-compiled with its own libpq,
# so no compiler or system libraries are needed
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# Final runtime stage
FROM mirror.gcr.io/library/python:3.11-slim

WORKDIR /app

COPY --from=builder /install /usr/local
COPY . .

# Run as non-root user for security compliance
RUN useradd -m appuser && chown -R appuser:appuser /app
USER appuser

EXPOSE 8000

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]
