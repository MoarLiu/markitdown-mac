#!/usr/bin/env python3
import argparse
import base64
import io
import json
import os
import sys
import traceback
from pathlib import Path

from markitdown import MarkItDown


def main() -> int:
    parser = argparse.ArgumentParser(description="Bundled MarkItDown runner for MarkItDown Mac.")
    parser.add_argument("input", help="Input file path")
    parser.add_argument("-o", "--output", required=True, help="Output Markdown path")
    parser.add_argument("--keep-data-uris", action="store_true", help="Keep embedded data URIs in markdown")
    parser.add_argument("--debug", action="store_true", help="Print a traceback when conversion fails")
    parser.add_argument("--force-llm-ocr", action="store_true", help="Force LLM Vision OCR instead of text extraction")
    parser.add_argument("--llm-model", help="OpenAI-compatible vision model to use for OCR")
    parser.add_argument("--llm-base-url", help="Optional OpenAI-compatible base URL")
    parser.add_argument("--llm-prompt", help="Prompt used for OCR extraction")
    args = parser.parse_args()

    input_path = Path(args.input)
    output_path = Path(args.output)

    try:
        if not input_path.is_file():
            raise FileNotFoundError(f"Input is not a file: {input_path}")

        output_path.parent.mkdir(parents=True, exist_ok=True)

        if args.force_llm_ocr:
            markdown = convert_with_llm_ocr(input_path, args)
        else:
            markitdown = MarkItDown(enable_plugins=False)
            result = markitdown.convert(str(input_path), keep_data_uris=args.keep_data_uris)
            markdown = result.markdown

        output_path.write_text(markdown, encoding="utf-8")
        print(json.dumps({"ok": True, "output": str(output_path)}, ensure_ascii=False))
        return 0
    except Exception as exc:
        print(f"{type(exc).__name__}: {exc}", file=sys.stderr)
        if args.debug:
            traceback.print_exc(file=sys.stderr)
        return 1


def convert_with_llm_ocr(input_path: Path, args: argparse.Namespace) -> str:
    client = make_openai_client(args)
    model = args.llm_model
    if not model:
        raise ValueError("--llm-model is required when --force-llm-ocr is used")

    if input_path.suffix.lower() == ".pdf":
        return ocr_pdf_pages(input_path, client, model, args.llm_prompt)

    markitdown = MarkItDown(
        enable_plugins=True,
        llm_client=client,
        llm_model=model,
        llm_prompt=args.llm_prompt,
    )
    result = markitdown.convert(str(input_path), keep_data_uris=args.keep_data_uris)
    return result.markdown


def make_openai_client(args: argparse.Namespace):
    api_key = os.environ.get("MARKITDOWN_LLM_API_KEY") or os.environ.get("OPENAI_API_KEY")
    if not api_key:
        raise ValueError("LLM Vision OCR requires an API key")

    from openai import OpenAI

    kwargs = {"api_key": api_key}
    if args.llm_base_url:
        kwargs["base_url"] = args.llm_base_url
    return OpenAI(**kwargs)


def ocr_pdf_pages(input_path: Path, client, model: str, prompt: str | None) -> str:
    import pypdfium2 as pdfium

    pdf = pdfium.PdfDocument(str(input_path))
    pages = []
    page_count = len(pdf)

    for index in range(page_count):
        page = pdf[index]
        bitmap = page.render(scale=300 / 72).to_pil()
        image_stream = io.BytesIO()
        bitmap.save(image_stream, format="PNG")
        image_stream.seek(0)

        text = extract_text_from_image(client, model, image_stream, prompt)
        if page_count > 1:
            pages.append(f"## Page {index + 1}\n\n{text}".strip())
        else:
            pages.append(text.strip())

    return "\n\n".join(part for part in pages if part)


def extract_text_from_image(client, model: str, image_stream: io.BytesIO, prompt: str | None) -> str:
    actual_prompt = prompt or (
        "Extract all text from this image. Return only the extracted text, "
        "preserving the original reading order and table structure when possible."
    )
    image_stream.seek(0)
    data_uri = "data:image/png;base64," + base64.b64encode(image_stream.read()).decode("utf-8")

    response = client.chat.completions.create(
        model=model,
        messages=[
            {
                "role": "user",
                "content": [
                    {"type": "text", "text": actual_prompt},
                    {"type": "image_url", "image_url": {"url": data_uri}},
                ],
            }
        ],
    )

    text = response.choices[0].message.content
    return text.strip() if text else ""


if __name__ == "__main__":
    raise SystemExit(main())
