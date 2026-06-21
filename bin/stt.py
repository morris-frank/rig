#!/usr/bin/env python3
"""AssemblyAI-powered speech-to-text CLI with Obsidian-friendly Markdown output."""

from __future__ import annotations

import argparse
import json
import mimetypes
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, NoReturn

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _cli_ui as ui


API_BASE_URL = "https://api.assemblyai.com"
LLM_GATEWAY_URL = "https://llm-gateway.assemblyai.com/v1/chat/completions"
DEFAULT_SPEECH_MODELS = ["universal-3-pro", "universal-2"]
DEFAULT_LLM_MODEL = "claude-sonnet-4-6"


def die(message: str, code: int = 1) -> NoReturn:
    ui.die(f"stt: {message}", code=code)


def warn(message: str) -> None:
    ui.warn(f"stt: {message}")


def timestamp_now() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat()


def parse_args() -> argparse.Namespace:
    parser = ui.parser(
        prog="stt",
        banner_command="stt",
        banner_subtitle="AssemblyAI to one Markdown note",
        description=(
            "Transcribe audio with AssemblyAI and write a single Obsidian-friendly "
            "Markdown note."
        ),
    )
    parser.add_argument("input", help="Local audio/video file path or remote URL")
    parser.add_argument(
        "output",
        nargs="?",
        help="Output Markdown path (default: <input>.stt.md or ./<url-basename>.stt.md)",
    )
    parser.add_argument("--title", help="Override the note title")
    parser.add_argument(
        "--language-code",
        help="Set a dominant language code manually instead of language detection",
    )
    parser.add_argument(
        "--language-detection",
        action=argparse.BooleanOptionalAction,
        default=True,
        help="Enable or disable AssemblyAI language detection (default: enabled)",
    )
    parser.add_argument(
        "--diarize",
        action=argparse.BooleanOptionalAction,
        default=False,
        help="Enable speaker labels / diarization",
    )
    parser.add_argument(
        "--speakers-expected",
        type=int,
        help="Expected speaker count for diarization",
    )
    parser.add_argument(
        "--entity-detection",
        action="store_true",
        help="Enable entity detection",
    )
    parser.add_argument(
        "--key-phrases",
        action="store_true",
        help="Enable key phrase extraction via auto highlights",
    )
    parser.add_argument(
        "--sentiment-analysis",
        action="store_true",
        help="Enable sentiment analysis",
    )
    parser.add_argument(
        "--topic-detection",
        action="store_true",
        help="Enable topic detection via IAB categories",
    )
    parser.add_argument(
        "--speaker-name",
        action="append",
        default=[],
        help="Known speaker name for speaker identification; repeatable",
    )
    parser.add_argument(
        "--speaker-role",
        action="append",
        default=[],
        help="Known speaker role for speaker identification; repeatable",
    )
    parser.add_argument(
        "--format-date",
        help="Custom formatting date pattern, for example mm/dd/yyyy or dd-mm-yyyy",
    )
    parser.add_argument(
        "--format-phone",
        help="Custom formatting phone pattern, for example (XXX) XXX-XXXX",
    )
    parser.add_argument(
        "--format-email",
        help="Custom formatting email pattern",
    )
    parser.add_argument(
        "--format-url",
        help="Custom formatting URL pattern",
    )
    parser.add_argument(
        "--format-currency",
        help="Custom formatting currency pattern",
    )
    parser.add_argument(
        "--format-utterances",
        action="store_true",
        help="Include formatted utterances when custom formatting is enabled",
    )
    parser.add_argument(
        "--summarize",
        action="store_true",
        help="Generate an AssemblyAI LLM Gateway summary section",
    )
    parser.add_argument(
        "--summary-prompt",
        help="Override the default summary prompt sent to AssemblyAI LLM Gateway",
    )
    parser.add_argument(
        "--auto-chapters",
        action="store_true",
        help="Generate chapter summaries from transcript paragraphs via AssemblyAI LLM Gateway",
    )
    parser.add_argument(
        "--chapter-paragraphs",
        type=int,
        default=2,
        help="Paragraphs per generated chapter when --auto-chapters is enabled (default: 2)",
    )
    parser.add_argument(
        "--llm-model",
        default=DEFAULT_LLM_MODEL,
        help=f"AssemblyAI LLM Gateway model to use (default: {DEFAULT_LLM_MODEL})",
    )
    parser.add_argument(
        "--poll-interval",
        type=float,
        default=3.0,
        help="Seconds between transcript status polls (default: 3)",
    )
    parser.add_argument(
        "--keep-filler-words",
        action="store_true",
        help="Keep filler words in the transcript",
    )
    parser.add_argument(
        "--speech-model",
        action="append",
        dest="speech_models",
        default=[],
        help="Speech model candidate; repeatable. Defaults to universal-3-pro and universal-2",
    )

    args = parser.parse_args()
    validate_args(args)
    return args


def validate_args(args: argparse.Namespace) -> None:
    if args.speakers_expected is not None and args.speakers_expected < 1:
        die("--speakers-expected must be at least 1")
    if args.chapter_paragraphs < 1:
        die("--chapter-paragraphs must be at least 1")
    if args.speaker_name and args.speaker_role:
        die("use either --speaker-name or --speaker-role, not both")
    if args.speaker_name or args.speaker_role:
        args.diarize = True
    if args.language_code:
        args.language_detection = False


def is_url(value: str) -> bool:
    parsed = urllib.parse.urlparse(value)
    return parsed.scheme in {"http", "https"}


def derive_output_path(input_value: str, explicit_output: str | None) -> Path:
    if explicit_output:
        return Path(explicit_output).expanduser()
    if is_url(input_value):
        parsed = urllib.parse.urlparse(input_value)
        base = Path(parsed.path or "transcript").name or "transcript"
        stem = Path(base).stem or "transcript"
        return Path.cwd() / f"{stem}.stt.md"
    input_path = Path(input_value).expanduser()
    return input_path.with_name(f"{input_path.stem}.stt.md")


def derive_title(input_value: str, output_path: Path, explicit_title: str | None) -> str:
    if explicit_title:
        return explicit_title
    if is_url(input_value):
        parsed = urllib.parse.urlparse(input_value)
        stem = Path(parsed.path or "transcript").stem or output_path.stem
        return stem.replace("_", " ").replace("-", " ").strip() or "Transcript"
    return Path(input_value).stem.replace("_", " ").replace("-", " ").strip() or output_path.stem


def request_json(
    method: str,
    url: str,
    api_key: str,
    *,
    payload: dict[str, Any] | None = None,
    data: bytes | None = None,
    content_type: str | None = "application/json",
) -> dict[str, Any]:
    headers = {"authorization": api_key}
    body: bytes | None = None
    if payload is not None:
        body = json.dumps(payload).encode("utf-8")
        headers["content-type"] = "application/json"
    elif data is not None:
        body = data
        if content_type:
            headers["content-type"] = content_type
    req = urllib.request.Request(url, data=body, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req) as response:
            return json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        body_text = exc.read().decode("utf-8", errors="replace")
        detail = body_text.strip() or str(exc)
        die(f"API request failed for {url}: {detail}", code=2)
    except urllib.error.URLError as exc:
        die(f"network error for {url}: {exc}", code=2)


def upload_local_file(path: Path, api_key: str) -> str:
    mime_type = mimetypes.guess_type(path.name)[0] or "application/octet-stream"
    with path.open("rb") as handle:
        data = handle.read()
    response = request_json(
        "POST",
        f"{API_BASE_URL}/v2/upload",
        api_key,
        data=data,
        content_type=mime_type,
    )
    upload_url = response.get("upload_url")
    if not upload_url:
        die("AssemblyAI upload response did not include upload_url", code=2)
    return upload_url


def build_transcript_payload(args: argparse.Namespace, audio_url: str) -> dict[str, Any]:
    payload: dict[str, Any] = {
        "audio_url": audio_url,
        "speech_models": args.speech_models or list(DEFAULT_SPEECH_MODELS),
        "speaker_labels": bool(args.diarize),
        "disfluencies": bool(args.keep_filler_words),
    }
    if args.language_detection:
        payload["language_detection"] = True
    if args.language_code:
        payload["language_code"] = args.language_code
    if args.speakers_expected is not None:
        payload["speakers_expected"] = args.speakers_expected
    if args.entity_detection:
        payload["entity_detection"] = True
    if args.key_phrases:
        payload["auto_highlights"] = True
    if args.sentiment_analysis:
        payload["sentiment_analysis"] = True
    if args.topic_detection:
        payload["iab_categories"] = True

    speech_understanding_request: dict[str, Any] = {}

    custom_formatting: dict[str, Any] = {}
    if args.format_date:
        custom_formatting["date"] = args.format_date
    if args.format_phone:
        custom_formatting["phone_number"] = args.format_phone
    if args.format_email:
        custom_formatting["email"] = args.format_email
    if args.format_url:
        custom_formatting["url"] = args.format_url
    if args.format_currency:
        custom_formatting["currency"] = args.format_currency
    if args.format_utterances:
        custom_formatting["format_utterances"] = True
    if custom_formatting:
        speech_understanding_request["custom_formatting"] = custom_formatting

    if args.speaker_name or args.speaker_role:
        known_values = args.speaker_name or args.speaker_role
        speaker_type = "name" if args.speaker_name else "role"
        speech_understanding_request["speaker_identification"] = {
            "speaker_type": speaker_type,
            "known_values": known_values,
        }

    if speech_understanding_request:
        payload["speech_understanding"] = {"request": speech_understanding_request}

    return payload


def poll_transcript(transcript_id: str, api_key: str, interval_seconds: float) -> dict[str, Any]:
    url = f"{API_BASE_URL}/v2/transcript/{transcript_id}"
    while True:
        transcript = request_json("GET", url, api_key)
        status = transcript.get("status")
        if status == "completed":
            return transcript
        if status == "error":
            die(f"transcription failed: {transcript.get('error', 'unknown error')}", code=2)
        ui.say(f"stt: transcript {transcript_id} status={status}")
        time.sleep(interval_seconds)


def fetch_paragraphs(transcript_id: str, api_key: str) -> list[dict[str, Any]]:
    response = request_json("GET", f"{API_BASE_URL}/v2/transcript/{transcript_id}/paragraphs", api_key)
    return response.get("paragraphs") or []


def call_llm_gateway(api_key: str, model: str, prompt: str, max_tokens: int = 1200) -> str:
    payload = {
        "model": model,
        "messages": [{"role": "user", "content": prompt}],
        "max_tokens": max_tokens,
    }
    response = request_json("POST", LLM_GATEWAY_URL, api_key, payload=payload)
    choices = response.get("choices") or []
    if not choices:
        die("LLM Gateway returned no choices", code=2)
    message = choices[0].get("message") or {}
    content = message.get("content")
    if isinstance(content, str):
        return content.strip()
    if isinstance(content, list):
        text_parts = [
            part.get("text", "")
            for part in content
            if isinstance(part, dict) and part.get("type") == "text"
        ]
        return "\n".join(text_parts).strip()
    die("LLM Gateway response had an unexpected content shape", code=2)


def ms_to_clock(milliseconds: int | None) -> str:
    if milliseconds is None:
        return "00:00"
    total_seconds = max(0, int(round(milliseconds / 1000)))
    hours, remainder = divmod(total_seconds, 3600)
    minutes, seconds = divmod(remainder, 60)
    if hours:
        return f"{hours:02d}:{minutes:02d}:{seconds:02d}"
    return f"{minutes:02d}:{seconds:02d}"


def yaml_scalar(value: Any) -> str:
    if value is None:
        return "null"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return str(value)
    text = str(value)
    escaped = text.replace("\\", "\\\\").replace('"', '\\"')
    return f'"{escaped}"'


def yaml_list(values: list[Any]) -> str:
    if not values:
        return "[]"
    return "[" + ", ".join(yaml_scalar(v) for v in values) + "]"


def build_frontmatter(
    args: argparse.Namespace,
    input_value: str,
    title: str,
    output_path: Path,
    transcript: dict[str, Any],
    features: list[str],
) -> str:
    utterances = transcript.get("utterances") or []
    speaker_count = len({u.get("speaker") for u in utterances if u.get("speaker") is not None})
    audio_duration_ms = transcript.get("audio_duration")
    audio_duration_seconds = None
    if audio_duration_ms is not None:
        audio_duration_seconds = round(float(audio_duration_ms) / 1000, 3)
    frontmatter_lines = [
        "---",
        f"title: {yaml_scalar(title)}",
        f"created: {yaml_scalar(timestamp_now())}",
        f"source_audio: {yaml_scalar(input_value)}",
        f"output_note: {yaml_scalar(str(output_path))}",
        f"transcript_id: {yaml_scalar(transcript.get('id'))}",
        f"status: {yaml_scalar(transcript.get('status'))}",
        f"language_code: {yaml_scalar(transcript.get('language_code'))}",
        f"audio_duration_seconds: {yaml_scalar(audio_duration_seconds)}",
        f"confidence: {yaml_scalar(transcript.get('confidence'))}",
        f"speech_model: {yaml_scalar(transcript.get('speech_model'))}",
        f"speaker_labels: {yaml_scalar(bool(transcript.get('utterances')))}",
        f"speaker_count: {yaml_scalar(speaker_count or None)}",
        f"features: {yaml_list(features)}",
        f"tags: {yaml_list(['transcript', 'assemblyai', 'stt'])}",
        "---",
    ]
    return "\n".join(frontmatter_lines)


def collect_features(args: argparse.Namespace) -> list[str]:
    features = ["transcription"]
    if args.diarize:
        features.append("speaker-diarization")
    if args.entity_detection:
        features.append("entity-detection")
    if args.key_phrases:
        features.append("key-phrases")
    if args.sentiment_analysis:
        features.append("sentiment-analysis")
    if args.topic_detection:
        features.append("topic-detection")
    if args.speaker_name or args.speaker_role:
        features.append("speaker-identification")
    if any(
        [
            args.format_date,
            args.format_phone,
            args.format_email,
            args.format_url,
            args.format_currency,
            args.format_utterances,
        ]
    ):
        features.append("custom-formatting")
    if args.summarize:
        features.append("summarization")
    if args.auto_chapters:
        features.append("auto-chapters")
    return features


def get_transcript_text(transcript: dict[str, Any]) -> str:
    su = transcript.get("speech_understanding") or {}
    response = su.get("response") or {}
    custom_formatting = response.get("custom_formatting") or {}
    formatted_text = custom_formatting.get("formatted_text")
    if formatted_text:
        return formatted_text.strip()
    return (transcript.get("text") or "").strip()


def get_output_utterances(transcript: dict[str, Any]) -> list[dict[str, Any]]:
    su = transcript.get("speech_understanding") or {}
    response = su.get("response") or {}
    custom_formatting = response.get("custom_formatting") or {}
    formatted_utterances = custom_formatting.get("formatted_utterances")
    if formatted_utterances:
        return formatted_utterances
    return transcript.get("utterances") or []


def render_overview(transcript: dict[str, Any], features: list[str]) -> str:
    values = {
        "Transcript ID": transcript.get("id"),
        "Status": transcript.get("status"),
        "Language": transcript.get("language_code"),
        "Duration": ms_to_clock(transcript.get("audio_duration")),
        "Confidence": transcript.get("confidence"),
        "Speech model": transcript.get("speech_model"),
        "Features": ", ".join(features),
    }
    lines = ["## Overview", ""]
    for label, value in values.items():
        if value in (None, "", "None"):
            continue
        lines.append(f"- **{label}:** {value}")
    return "\n".join(lines)


def render_summary_section(api_key: str, model: str, transcript_text: str, prompt_override: str | None) -> str:
    prompt = prompt_override or (
        "Create an Obsidian-friendly markdown summary of this transcript. "
        "Use these sections only when supported by the source: Summary, Decisions, "
        "Action Items, Open Questions. Keep it concise and factual."
    )
    llm_prompt = f"{prompt}\n\nTranscript:\n{transcript_text}"
    return "## Summary\n\n" + call_llm_gateway(api_key, model, llm_prompt, max_tokens=1000)


def chunk_paragraphs(paragraphs: list[dict[str, Any]], step: int) -> list[list[dict[str, Any]]]:
    return [paragraphs[index : index + step] for index in range(0, len(paragraphs), step)]


def render_auto_chapters(
    api_key: str,
    model: str,
    transcript_id: str,
    chapter_paragraphs: int,
) -> str:
    paragraphs = fetch_paragraphs(transcript_id, api_key)
    if not paragraphs:
        return "## Chapters\n\n_No paragraph data returned by AssemblyAI._"

    groups = chunk_paragraphs(paragraphs, chapter_paragraphs)
    sections = ["## Chapters", ""]
    for index, group in enumerate(groups, start=1):
        combined_text = " ".join((item.get("text") or "").strip() for item in group).strip()
        if not combined_text:
            continue
        start = group[0].get("start")
        end = group[-1].get("end")
        prompt = (
            "Write markdown for one transcript chapter.\n"
            "Return exactly these lines:\n"
            f"### Chapter {index}: <headline>\n"
            f"- Time: {ms_to_clock(start)}-{ms_to_clock(end)}\n"
            "- Gist: <one sentence>\n"
            "\n"
            "<one short paragraph summary>\n\n"
            f"Transcript section:\n{combined_text}"
        )
        rendered = call_llm_gateway(api_key, model, prompt, max_tokens=350)
        sections.append(rendered.strip())
        sections.append("")
    return "\n".join(sections).rstrip()


def render_transcript_section(transcript: dict[str, Any]) -> str:
    utterances = get_output_utterances(transcript)
    if utterances:
        lines = ["## Transcript", ""]
        for utterance in utterances:
            speaker = utterance.get("speaker")
            text = (utterance.get("text") or "").strip()
            if not text:
                continue
            start = ms_to_clock(utterance.get("start"))
            end = ms_to_clock(utterance.get("end"))
            speaker_label = f"Speaker {speaker}" if speaker not in (None, "") else "Speaker"
            lines.append(f"### {speaker_label} [{start}-{end}]")
            lines.append("")
            lines.append(text)
            lines.append("")
        return "\n".join(lines).rstrip()

    text = get_transcript_text(transcript)
    return f"## Transcript\n\n{text}" if text else "## Transcript\n\n_No transcript text returned._"


def render_key_phrases(transcript: dict[str, Any]) -> str:
    results = (((transcript.get("auto_highlights_result") or {}).get("results")) or [])
    if not results:
        return "## Key Phrases\n\n_No key phrases returned._"
    lines = ["## Key Phrases", ""]
    for item in results:
        timestamps = item.get("timestamps") or []
        first = timestamps[0] if timestamps else {}
        span = ""
        if first:
            span = f" ({ms_to_clock(first.get('start'))}-{ms_to_clock(first.get('end'))})"
        lines.append(f"- **{item.get('text')}** x{item.get('count')}{span}")
    return "\n".join(lines)


def render_entities(transcript: dict[str, Any]) -> str:
    entities = transcript.get("entities") or []
    if not entities:
        return "## Entities\n\n_No entities returned._"
    lines = ["## Entities", ""]
    for entity in entities:
        lines.append(
            f"- **{entity.get('text')}** ({entity.get('entity_type')}) "
            f"[{ms_to_clock(entity.get('start'))}-{ms_to_clock(entity.get('end'))}]"
        )
    return "\n".join(lines)


def render_sentiment(transcript: dict[str, Any]) -> str:
    results = transcript.get("sentiment_analysis_results") or []
    if not results:
        return "## Sentiment\n\n_No sentiment analysis returned._"
    counts = Counter(item.get("sentiment") for item in results if item.get("sentiment"))
    lines = ["## Sentiment", ""]
    lines.append(
        "- **Counts:** "
        + ", ".join(f"{label.lower()}={count}" for label, count in sorted(counts.items()))
    )
    lines.append("")
    for item in results[:20]:
        lines.append(
            f"- **{item.get('sentiment')}** ({item.get('confidence')}) "
            f"[{ms_to_clock(item.get('start'))}-{ms_to_clock(item.get('end'))}] {item.get('text')}"
        )
    if len(results) > 20:
        lines.append(f"- _{len(results) - 20} more sentiment spans omitted from the note._")
    return "\n".join(lines)


def render_topics(transcript: dict[str, Any]) -> str:
    result = transcript.get("iab_categories_result") or {}
    summary = result.get("summary") or {}
    detailed = result.get("results") or []
    if not summary and not detailed:
        return "## Topics\n\n_No topic detection output returned._"
    lines = ["## Topics", ""]
    if summary:
        for label, relevance in sorted(summary.items(), key=lambda item: item[1], reverse=True):
            lines.append(f"- **{label}:** {round(float(relevance) * 100, 1)}%")
        lines.append("")
    for item in detailed[:12]:
        labels = ", ".join(
            f"{entry.get('label')} ({round(float(entry.get('relevance', 0)) * 100, 1)}%)"
            for entry in item.get("labels") or []
        )
        stamp = item.get("timestamp") or {}
        lines.append(
            f"- [{ms_to_clock(stamp.get('start'))}-{ms_to_clock(stamp.get('end'))}] "
            f"{labels}: {item.get('text')}"
        )
    if len(detailed) > 12:
        lines.append(f"- _{len(detailed) - 12} more topic spans omitted from the note._")
    return "\n".join(lines)


def render_formatting_section(transcript: dict[str, Any]) -> str:
    su = transcript.get("speech_understanding") or {}
    response = su.get("response") or {}
    formatting = response.get("custom_formatting") or {}
    if not formatting:
        return ""
    lines = ["## Formatting", ""]
    formatted_text = formatting.get("formatted_text")
    if formatted_text:
        lines.append("### Formatted Text")
        lines.append("")
        lines.append(formatted_text.strip())
        lines.append("")
    mapping = formatting.get("mapping") or {}
    if mapping:
        lines.append("### Replacements")
        lines.append("")
        for original, formatted in mapping.items():
            lines.append(f"- `{original}` -> `{formatted}`")
    return "\n".join(lines).rstrip()


def render_speaker_identification(args: argparse.Namespace) -> str:
    values = args.speaker_name or args.speaker_role
    if not values:
        return ""
    kind = "name" if args.speaker_name else "role"
    lines = ["## Speaker Identification", "", f"- **Type:** {kind}", f"- **Known values:** {', '.join(values)}"]
    return "\n".join(lines)


def main() -> None:
    args = parse_args()
    if ui.should_show_banner():
        ui.print_banner("stt", "AssemblyAI to one Markdown note")
    api_key = os.environ.get("ASSEMBLYAI_API_KEY")
    if not api_key:
        die("ASSEMBLYAI_API_KEY is not set", code=2)

    output_path = derive_output_path(args.input, args.output)
    title = derive_title(args.input, output_path, args.title)
    features = collect_features(args)

    if is_url(args.input):
        audio_url = args.input
    else:
        input_path = Path(args.input).expanduser()
        if not input_path.is_file():
            die(f"input file not found: {input_path}")
        ui.say(f"stt: uploading {input_path}")
        audio_url = upload_local_file(input_path, api_key)

    payload = build_transcript_payload(args, audio_url)
    ui.say("stt: submitting transcript request")
    submission = request_json("POST", f"{API_BASE_URL}/v2/transcript", api_key, payload=payload)
    transcript_id = submission.get("id")
    if not transcript_id:
        die("AssemblyAI transcript submission returned no id", code=2)

    transcript = poll_transcript(transcript_id, api_key, args.poll_interval)
    transcript_text = get_transcript_text(transcript)
    if not transcript_text:
        warn("completed transcript has no text")

    parts = [
        build_frontmatter(args, args.input, title, output_path, transcript, features),
        f"# {title}",
        "",
        render_overview(transcript, features),
        "",
    ]

    if args.summarize:
        parts.extend([render_summary_section(api_key, args.llm_model, transcript_text, args.summary_prompt), ""])
    if args.auto_chapters:
        parts.extend([render_auto_chapters(api_key, args.llm_model, transcript_id, args.chapter_paragraphs), ""])

    formatting_section = render_formatting_section(transcript)
    if formatting_section:
        parts.extend([formatting_section, ""])

    speaker_identification_section = render_speaker_identification(args)
    if speaker_identification_section:
        parts.extend([speaker_identification_section, ""])

    if args.key_phrases:
        parts.extend([render_key_phrases(transcript), ""])
    if args.entity_detection:
        parts.extend([render_entities(transcript), ""])
    if args.sentiment_analysis:
        parts.extend([render_sentiment(transcript), ""])
    if args.topic_detection:
        parts.extend([render_topics(transcript), ""])

    parts.append(render_transcript_section(transcript))
    markdown = "\n".join(parts).strip() + "\n"

    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(markdown, encoding="utf-8")
    ui.ok(f"stt wrote {output_path}")


if __name__ == "__main__":
    main()
