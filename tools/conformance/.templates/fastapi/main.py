from fastapi import FastAPI

app = FastAPI(title="demo")


@app.get("/")
def root():
    return {"message": "Bonjour depuis demo"}


@app.get("/items/{item_id}")
def read_item(item_id: int, q: str | None = None):
    return {"item_id": item_id, "q": q}
