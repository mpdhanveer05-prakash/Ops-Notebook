# Stand-in image for the Brewbase Python services used in C12 labs 13 to 15 (not the real Brewbase code).
FROM python:3.12-slim
RUN pip install --no-cache-dir "psycopg[binary]==3.2.3"
RUN useradd --system --uid 10001 --no-create-home brew
WORKDIR /app
COPY brewbase_sim.py test_flow.py VERSION /app/
USER 10001
CMD ["python", "-u", "/app/brewbase_sim.py"]
