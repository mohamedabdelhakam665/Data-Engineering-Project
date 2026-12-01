
FROM python:3.13.11-slim

COPY --from=ghcr.io/astral-sh/uv:latest /uv /bin/

WORKDIR /code

ENV PATH="/code/.venv/bin:$PATH"

COPY pyproject.toml .python-version uv.lock ./

RUN uv sync --locked

COPY scripts/ ./scripts/
COPY data/ ./data/
COPY sql/ ./sql/

ENTRYPOINT ["python", "/code/scripts/ingest_data.py"]
