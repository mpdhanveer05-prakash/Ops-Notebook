from brewctl.logparse import parse_line, summarise

LINE = '10.0.0.7 - - [12/Nov/2026:02:00:01 +0000] "GET /menu HTTP/1.1" 503 - "-" "curl/8.5.0"'


def test_parse_line_fields():
    rec = parse_line(LINE)
    assert rec["path"] == "/menu"
    assert rec["status"] == 503
    assert rec["size"] == 0  # "-" means no body


def test_parse_line_malformed_returns_none():
    assert parse_line("rotated at 02:00") is None


def test_summarise_counts_errors_and_malformed():
    lines = [LINE, LINE.replace("503", "200"), "junk", ""]
    s = summarise(lines)
    assert s["requests"] == 2
    assert s["errors_5xx"] == 1
    assert s["error_rate_pct"] == 50.0
    assert s["malformed"] == 1
    assert s["top_paths"] == [("/menu", 2)]


def test_summarise_empty_input_has_zero_rate():
    assert summarise([])["error_rate_pct"] == 0.0
