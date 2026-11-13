FROM python:3.12-slim
WORKDIR /app
COPY orders_api.py .
ENV PORT=3000
EXPOSE 3000
USER nobody
CMD ["python", "orders_api.py"]
