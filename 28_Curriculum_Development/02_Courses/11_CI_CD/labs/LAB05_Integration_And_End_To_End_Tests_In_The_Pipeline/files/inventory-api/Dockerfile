FROM python:3.13-slim
WORKDIR /app
COPY inventory.py .
USER nobody
EXPOSE 5000
CMD ["python", "inventory.py"]
