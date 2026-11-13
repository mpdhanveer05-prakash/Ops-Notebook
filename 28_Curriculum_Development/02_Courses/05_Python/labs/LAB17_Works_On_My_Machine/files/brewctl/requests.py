# Scratch file: quick manual test of the orders API. (Kept "for later".)
import requests

r = requests.get("http://127.0.0.1:3000/orders", timeout=5)
print(r.status_code, r.json())
