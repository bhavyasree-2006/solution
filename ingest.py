import os
import json
import fitz  # PyMuPDF
import faiss
import numpy as np
from pathlib import Path
from sentence_transformers import SentenceTransformer

EMB_MODEL = "sentence-transformers/all-MiniLM-L6-v2"  # fast, good baseline
CHUNK_TOKENS = 900
CHUNK_OVERLAP = 120


def read_pdf(path):
    doc = fitz.open(path)
    pages = []
    for i, page in enumerate(doc):
        text = page.get_text("text")
        pages.append({"page": i + 1, "text": text})
    return pages


def split_into_chunks(pages):
    # naive sentence split; good enough for hackathon
    import re

    chunks = []
    buf, tok_count = [], 0
    for p in pages:
        sents = re.split(r'(?<=[.!?])\s+', p["text"])  # basic sentence boundary
        for s in sents:
            if not s.strip():
                continue
            tokens = s.split()  # proxy for length
            if tok_count + len(tokens) > CHUNK_TOKENS and buf:
                chunks.append({"text": " ".join(buf), "page": p["page"]})
                # overlap
                overlap_tokens = " ".join(" ".join(buf).split()[-CHUNK_OVERLAP:])
                buf = [overlap_tokens, s]
                tok_count = len(overlap_tokens.split()) + len(tokens)
            else:
                buf.append(s)
                tok_count += len(tokens)
        if buf:
            chunks.append({"text": " ".join(buf), "page": p["page"]})
            buf = []
            tok_count = 0
    return chunks


def ensure_dirs():
    Path("data/index").mkdir(parents=True, exist_ok=True)
    Path("data/pdfs").mkdir(parents=True, exist_ok=True)


def main():
    ensure_dirs()
    pdf_dir = Path("data/pdfs")
    files = list(pdf_dir.glob("*.pdf"))
    if not files:
        print("Put PDFs in data/pdfs and rerun.")
        return

    model = SentenceTransformer(EMB_MODEL)
    texts, metas = [], []
    for f in files:
        pages = read_pdf(f)
        chunks = split_into_chunks(pages)
        for ch in chunks:
            texts.append(ch["text"])
            metas.append({"file": f.name, "page": ch["page"]})

    embeddings = model.encode(texts, show_progress_bar=True, normalize_embeddings=True)
    dim = embeddings.shape[1]
    index = faiss.IndexFlatIP(dim)
    index.add(np.array(embeddings, dtype=np.float32))

    faiss.write_index(index, "data/index/faiss.index")
    with open("data/index/meta.json", "w", encoding="utf-8") as f:
        json.dump({"texts": texts, "metas": metas}, f, ensure_ascii=False)

    print(f"Indexed {len(texts)} chunks from {len(files)} PDFs.")


if __name__ == "__main__":
    main()

