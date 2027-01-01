FROM debian:bookworm-slim AS client
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils zip libglu1-mesa && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch 3.47.9 https://github.com/flutter/flutter.git /opt/flutter
ENV PATH="/opt/flutter/bin:${PATH}" CI=true TAR_OPTIONS=--no-same-owner
WORKDIR /src
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get --enforce-lockfile
COPY lib lib
COPY web web
RUN flutter build web --release --no-pub --no-wasm-dry-run --no-web-resources-cdn \
    --dart-define=BACKEND=true --dart-define=CLOSED_BETA=true --dart-define=LIVE_DEMO=true && \
    sha256sum build/web/main.dart.js | cut -d' ' -f1 > build/web/release.txt

FROM python:3.14-slim
ENV WEB_DIR=/srv/web PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
WORKDIR /srv/backend
RUN apt-get update && apt-get install -y --no-install-recommends tesseract-ocr tesseract-ocr-eng libgomp1 && rm -rf /var/lib/apt/lists/*
COPY backend/requirements.lock .
RUN python -m pip install --no-cache-dir -r requirements.lock && python -m pip check
# CPU-only FLAN-T5 Small (Apache 2.0). Only the tokenizer and ONNX runtime are used.
RUN python -m pip install --no-cache-dir onnxruntime==1.32.0 tokenizers==0.22.2 && python -m pip check
ENV FINSIGHT_FLAN_DIR=/opt/flan
COPY backend/app/intelligence/install_flan.py /tmp/install_flan.py
RUN python /tmp/install_flan.py /opt/flan
COPY backend/alembic.ini backend/live_demo.py backend/cloud_demo.py ./
COPY backend/app app
ENV FINSIGHT_GUIDANCE=/srv/backend/guidance.json
RUN python -m app.intelligence.hybrid "$FINSIGHT_GUIDANCE"
COPY backend/migrations migrations
COPY --from=client /src/build/web /srv/web
USER 10001:10001
RUN echo '{"prompt":"Select a check","choices":["Review bills","Compare income"]}' | python app/intelligence/flan_worker.py
CMD ["python", "cloud_demo.py"]
