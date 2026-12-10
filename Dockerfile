FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1

# Install git and CA certificates for cloning/pushing the orphan data branch
RUN apt-get update \
    && apt-get install -y --no-install-recommends git ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Create a non-root user
RUN useradd --create-home --shell /bin/sh appuser

WORKDIR /app

# Install Python dependencies first for better layer caching
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt

# Copy project files
COPY pyproject.toml pytest.ini generate_report.py generate_heatmap.py ./
COPY tests/ ./tests/
COPY docker/ ./docker/

# Install git askpass helper and make scripts executable
RUN cp /app/docker/git-askpass.sh /usr/local/bin/git-askpass.sh \
    && chmod 755 /usr/local/bin/git-askpass.sh /app/docker/entrypoint.sh \
    && mkdir -p /app/data /app/public \
    && chown -R appuser:appuser /app

USER appuser

ENTRYPOINT ["/app/docker/entrypoint.sh"]
