FROM mirror.gcr.io/library/python:3.11-slim

WORKDIR /app

# psycopg2-binary ships pre-compiled with its own libpq,
# so no compiler or system libraries are needed.
# Copy only the requirements first, so the pip layer is reused
# when only application code changes.
COPY requirements.txt .
RUN PYTHONDONTWRITEBYTECODE=1 pip install --no-cache-dir -r requirements.txt

COPY . .

# Run as non-root user for security compliance
RUN useradd -m appuser && chown -R appuser:appuser /app
USER appuser

EXPOSE 8000

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]
