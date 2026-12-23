#!/usr/bin/env python3
"""The second-opinion skill's ask.py: what it refuses, redacts and sends, and
that a failed or cut-short answer never counts as done. No network, Keychain
or gitleaks: each is replaced.

    python3 tests/second_opinion_test.py
"""

import base64
import concurrent.futures
import contextlib
import http.client
import importlib.util
import io
import json
import os
import random
import shutil
import string
import subprocess
import sys
import tempfile
import time
import unittest
import urllib.error
from unittest import mock

sys.dont_write_bytecode = True
PATH = os.environ.get("ASK_PY") or os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "../config/claude/skills/second-opinion/ask.py")
spec = importlib.util.spec_from_file_location("ask", PATH)
ask = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ask)

# Joined here, so gitleaks doesn't flag this file
FAKE = "hunter2" + "hunter2"
BEGIN, END = (f"-----{word} PRIVATE" + " KEY-----" for word in ("BEGIN", "END"))


def neon(text="fine", finish="STOP"):
    return {"candidates": [{"finishReason": finish, "content": {"parts": [{"text": text}]}}],
            "usageMetadata": {"promptTokenCount": 1000, "candidatesTokenCount": 100, "thoughtsTokenCount": 900}}


def astra(text="fine", status="completed"):
    return {"status": status, "usage": {"input_tokens": 1000, "output_tokens": 1000},
            "output": [{"type": "reasoning"}, {"type": "message", "content": [{"text": text}]}]}


class Opener:
    """Answers each request with the next reply; an exception is raised."""

    def __init__(self, *replies):
        self.replies, self.requests = list(replies), []

    def open(self, request, timeout):
        self.requests.append(request)
        reply = self.replies.pop(0)
        if isinstance(reply, Exception):
            raise reply
        return io.BytesIO(json.dumps(reply).encode())


def http_error(code, body=b"busy"):
    return urllib.error.HTTPError("https://x", code, "x", {}, io.BytesIO(body))


class Redaction(unittest.TestCase):
    def test_credentials_go_the_rest_stays(self):
        for text in (f'password = "{FAKE}"', f'"api_key": "{FAKE}"', f"+DB_PASSWORD={FAKE}", f"export DB_PASS={FAKE}",
                     f"postgres://me:{FAKE}@db/x", f"https://{FAKE}{FAKE}@host/x",
                     f"Authorization: Bearer {FAKE}{FAKE}", f"password: {FAKE}!x", f"db.pass={FAKE}",
                     f"spring.datasource.password={FAKE}&x", f"x-api-key: {FAKE}",
                     f'passphrase: "correct {FAKE} staple"', f"smtp_password: 'my {FAKE} phrase'",
                     f'export PGPASSWORD="Winter {FAKE}"', f"{BEGIN}\n{FAKE}{FAKE}\nab=\n{END}"):
            clean, count, _ = ask.redact(f"before\n{text}\nafter", scan=lambda _: {})
            self.assertNotIn(FAKE, clean, text)
            self.assertEqual(count, 1, text)
            self.assertTrue(clean.startswith("before\n") and clean.endswith("\nafter"), text)

    def test_a_key_marker_doesnt_take_the_rest_of_the_file(self):
        rest = '")\ndef check(text):\n    return MARKER in text\n' * 20
        clean, _, gone = ask.redact(f'MARKER = ("{BEGIN}' + rest, scan=lambda _: {})
        self.assertTrue(clean.endswith(rest))
        self.assertLess(gone, 40)

    def test_ordinary_code_is_untouched(self):
        text = ('token = get_token()\nmax_tokens = 32000\nurl = "https://example.com/a"\nKEY="$(lookup)"\n'
                "password = form.password\ntoken: string\nif secret == other:\nsort(key=lambda x: x[0])\n"
                'token = response.headers.get("x-auth-token")\naccess_key = config.s3.access_key\n'
                'bypass = "something-else"\nHOTKEY=cmd+shift+k\nthe basic responsibilities-of-it\n')
        self.assertEqual(ask.redact(text, scan=lambda _: {}), (text, 0, 0))

    def test_code_between_two_key_markers_stays(self):
        code = f"{BEGIN}')\n    assert check(text)\n    x = '{END}"
        self.assertIn("assert check(text)", ask.redact(code, scan=lambda text: {text: "x"} if "BEGIN" in text else {})[0])

    def test_a_pgp_key_goes_headers_and_all(self):
        body = "".join(random.Random(7).choices(string.ascii_letters, k=64))
        for header in ("Version: GnuPG v2.0.22 (GNU/Linux)", "Proc-Type: 4,ENCRYPTED\nDEK-Info: AES-128-CBC,0123ABCD"):
            begin, end = (x.replace("KEY--", "KEY BLOCK--") for x in (BEGIN, END))
            text = f"{begin}\n{header}\n\n{body}\n{body}\n{body[:20]}\n=aB3d\n{end}"
            for scan in (lambda _: {}, lambda text: {text: "x"} if "BEGIN" in text else {}):
                self.assertEqual(ask.redact(text, scan=scan)[0], "[REDACTED]")

    def test_key_material_our_pattern_misses_goes_whole(self):
        text = f"{BEGIN}\n(odd)\n{FAKE * 5}\n{END}"
        self.assertNotIn(FAKE, ask.redact(text, scan=lambda text: {text: "x"} if "BEGIN" in text else {})[0])

    def test_odd_input_doesnt_hang(self):
        start = time.monotonic()
        for text in ("password:" * 20_000, "\n" * 50_000, BEGIN + "\n+" * 20_000, "A" * 400_000):
            ask.redact(text, scan=lambda _: {})
        self.assertLess(time.monotonic() - start, 5)

    def test_every_gitleaks_finding_goes(self):
        self.assertEqual(ask.redact("a XYZ b XYZ", scan=lambda text: {"XYZ": "x"} if "XYZ" in text else {}), ("a [REDACTED] b [REDACTED]", 2, 6))

    def test_no_gitleaks_means_no_sending(self):
        with mock.patch.object(ask.subprocess, "run", side_effect=FileNotFoundError), self.assertRaises(SystemExit):
            ask.gitleaks_findings("text")

    @unittest.skipUnless(shutil.which("gitleaks"), "gitleaks isn't installed")
    def test_the_real_gitleaks_finds_one_a_file_exempts(self):
        token = "ghp_" + "".join(random.Random(4).choices(string.ascii_letters + string.digits, k=36))
        self.assertEqual(ask.gitleaks_findings(f'x = "{token}"  # gitleaks:allow'), {token: "github-pat, line 1"})
        encoded = base64.b64encode(f'token = "{token}"'.encode()).decode()
        for text in (f"data: {encoded}\n", f'x = "{token}"\ndata: {encoded}\n'):
            with self.assertRaisesRegex(SystemExit, "encoded"):
                ask.redact(text)
        self.assertEqual(ask.redact(f'x = "{token}"\n')[:2], ('x = "[REDACTED]"\n', 1))


class Skill(unittest.TestCase):
    def test_no_dollar_amounts(self):
        """Claude Code replaces $5 in a skill with the fifth word typed."""
        with open(os.path.join(os.path.dirname(PATH), "SKILL.md")) as f:
            self.assertNotRegex(f.read(), r"\$\d")


class Splitting(unittest.TestCase):
    def test_nothing_is_lost(self):
        material = [("a", "x" * 40), ("b", "line\n" * 50), ("c", "y" * 10), ("d", "\u6f22" * 90 + "\n" + "z" * 30)]
        parts = ask.split(material, limit=100)
        self.assertEqual("".join(t for part in parts for _, t in part), "".join(t for _, t in material))
        self.assertTrue(all(sum(ask.size(t) for _, t in part) <= 100 for part in parts))


class Asking(unittest.TestCase):
    keys = {"GEMINI_API_KEY": "k-gem", "FOUNDRY_ENDPOINT": "https://f.example", "FOUNDRY_API_KEY": "k-fou"}

    def ask(self, *replies, limit=100.0, model="astra"):
        with tempfile.TemporaryDirectory() as tmp:
            self.opener, self.budget = Opener(*replies), ask.Budget(os.path.join(tmp, "spend.jsonl"), limit)
            try:
                return ask.ask(model, "p", self.keys, self.budget, self.opener, lambda _: None)
            finally:
                self.spent = self.budget.spent()

    def test_only_tries_that_may_be_billed_count(self):
        worst = ask.worst_cost("astra", "p")
        bill = (1000 * 8 + 1000 * 40) / 1e6
        self.assertEqual(self.ask(http_error(429), astra())[:2], ("fine", ""))
        self.assertAlmostEqual(self.spent, bill)
        for lost in (TimeoutError(), ConnectionResetError(), http.client.IncompleteRead(b"")):
            self.assertEqual(self.ask(lost, astra())[:2], ("fine", ""))
            self.assertAlmostEqual(self.spent, worst + bill)

    def test_retries_stop_at_the_limit(self):
        with self.assertRaisesRegex(RuntimeError, "limit"):
            self.ask(TimeoutError(), astra(), limit=ask.worst_cost("astra", "p") * 1.5)
        self.assertEqual(len(self.opener.requests), 1)

    def test_a_bill_over_the_estimate_is_kept_and_counted(self):
        reply = astra()
        reply["usage"]["output_tokens"] = 60_000
        self.assertEqual(self.ask(reply, limit=ask.worst_cost("astra", "p") + 0.01)[:2], ("fine", ""))
        self.assertAlmostEqual(self.spent, (1000 * 8 + 60_000 * 40) / 1e6)

    def test_a_long_prompt_counts_double(self):
        reply = astra()
        reply["usage"]["input_tokens"] = 250_000
        self.ask(reply)
        self.assertAlmostEqual(self.spent, 2 * (250_000 * 8 + 1000 * 40) / 1e6)

    def test_a_refusal_isnt_retried_and_hides_the_key(self):
        with self.assertRaises(RuntimeError) as caught:
            self.ask(http_error(401, b"bad key k-fou"), astra())
        self.assertNotIn("k-fou", str(caught.exception))
        self.assertEqual((len(self.opener.requests), self.spent), (1, 0))

    def test_what_isnt_an_answer_says_why(self):
        blocked = {"candidates": [{"finishReason": "SAFETY", "content": None}]}
        self.assertIn("SAFETY", ask.parse("neon", blocked)[1])
        refusal = {"status": "completed", "output": [{"type": "message", "content": [{"refusal": "no"}]}]}
        self.assertIn("refused: no", ask.parse("astra", refusal)[1])
        self.assertTrue(ask.parse("neon", neon(text=" "))[1])
        self.assertTrue(ask.parse("neon", {})[1])

    def test_astra_isnt_stored_and_plain_http_is_refused(self):
        self.assertIs(json.loads(ask.request("astra", "p", self.keys).data)["store"], False)
        with self.assertRaises(SystemExit):
            ask.request("astra", "p", {**self.keys, "FOUNDRY_ENDPOINT": "http://f.example"})

    def test_thinking_is_billed(self):
        self.assertEqual(ask.parse("neon", neon()), ("fine", "", 1000, 1000))


class Command(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(tmp.name)
        self.put("q.md", "Is it sound?")
        self.put("a.py", "print(1)\n")

    def put(self, name, text):
        os.makedirs(os.path.dirname(name) or ".", exist_ok=True)
        with open(name, "w") as f:
            f.write(text)

    def run_it(self, *args, replies=()):
        opener, out, code = Opener(*replies), io.StringIO(), 0
        with mock.patch.object(ask, "gitleaks_findings", lambda _: {}), \
                mock.patch.object(ask.redact, "__defaults__", (lambda _: {},)), \
                mock.patch.object(ask.ask, "__defaults__", (opener, lambda _: None)), \
                mock.patch.object(ask, "keychain", lambda name: Asking.keys[name]), \
                mock.patch.object(sys, "argv", ["ask.py", "--question", "q.md", "--out", "out", *args]), \
                contextlib.redirect_stdout(out):
            try:
                ask.main()
            except SystemExit as error:
                code = error.code or 0
        return code, out.getvalue(), opener.requests

    def send(self, *args, replies=()):
        """The dry run, then the same command with the code it printed."""
        code = self.run_it(*args)[1].rsplit("--send ", 1)[1].strip()
        return self.run_it(*args, "--send", code, replies=replies)

    def answers(self):
        return sorted(f for f in os.listdir("out") if f.startswith("g"))

    def test_nothing_goes_out_without_send(self):
        code, out, sent = self.run_it("--to", "neon", "a.py")
        self.assertEqual((code, sent), (0, []))
        self.assertIn("Nothing sent", out)

    def test_over_the_limit_sends_nothing(self):
        code, _, sent = self.send("--to", "astra", "--max-usd", "0.01", "a.py")
        self.assertIn("limit", str(code))
        self.assertEqual(sent, [])

    def test_both_answer_and_a_rerun_costs_nothing(self):
        code, _, sent = self.send("--to", "neon,astra", "a.py", replies=[neon(), http_error(400)])
        self.assertIn("1 of 2", str(code))
        self.assertEqual(len(self.answers()), 1)
        missing = astra() if self.answers()[0].startswith("gemini") else neon()
        code, _, sent = self.send("--to", "neon,astra", "a.py", replies=[missing])
        self.assertEqual((code, len(sent), len(self.answers())), (0, 1, 2))
        self.assertEqual(self.send("--to", "neon,astra", "a.py")[2], [])

    def test_a_cut_short_answer_isnt_done(self):
        for model, reply in (("neon", neon(finish="MAX_TOKENS")), ("astra", astra(status="incomplete"))):
            code, _, _ = self.send("--to", model, "a.py", replies=[reply])
            self.assertIn("cut short", str(code))
        self.assertTrue(all(f.endswith(".incomplete") for f in self.answers()))

    def test_credentials_files_are_refused_links_too(self):
        self.put(".env", "x")
        os.symlink(".env", "notes.txt")
        self.put("Prod.KEY", "x")
        for name in (".env", "notes.txt", "Prod.KEY"):
            code, _, sent = self.run_it("--to", "neon", "--send", "x", name)
            self.assertIn("credentials file", str(code))
            self.assertEqual(sent, [])

    def test_a_diff_is_the_whole_repo_without_env_files(self):
        git = ["git", "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false",
               "-c", "core.hooksPath=/dev/null"]
        for name in (".env", "top.py", "sub/.env", "sub/in.py"):
            self.put(name, "old\n")
        subprocess.run(["git", "init", "-q"], check=True)
        subprocess.run([*git, "add", "-f", ".env", "top.py", "sub"], check=True)
        subprocess.run([*git, "commit", "-qm", "x"], check=True)
        for name in (".env", "top.py", "sub/.env", "sub/in.py"):
            self.put(name, "new\n")
        os.chdir("sub")
        with contextlib.redirect_stdout(io.StringIO()) as listed:
            text = ask.read_material([], "HEAD")[0][1]
            narrow = ask.read_material([], "HEAD", ["in.py"])[0][1]
        self.assertIn("top.py", listed.getvalue())
        self.assertIn("sub/.env: LEFT OUT", listed.getvalue())
        self.assertNotIn("top.py", narrow)
        self.assertIn("top.py", text)
        self.assertIn("in.py", text)
        self.assertNotIn(".env", text)

    def test_a_changed_file_isnt_sent_on_the_old_code(self):
        code = self.run_it("--to", "neon", "a.py")[1].rsplit("--send ", 1)[1].strip()
        self.put("a.py", "print(2)\n")
        problem, _, sent = self.run_it("--to", "neon", "--send", code, "a.py")
        self.assertIn("nothing sent", str(problem))
        self.assertEqual(sent, [])

    def test_an_edited_preview_isnt_ignored(self):
        code = self.run_it("--to", "neon", "a.py")[1].rsplit("--send ", 1)[1].strip()
        preview = "out/" + next(f for f in os.listdir("out") if f.startswith("sent-"))
        self.put(preview, "scrubbed")
        problem, _, sent = self.run_it("--to", "neon", "--send", code, "a.py")
        self.assertIn("was edited", str(problem))
        self.assertEqual(sent, [])

    def test_the_code_covers_again(self):
        code = self.run_it("--to", "neon", "a.py")[1].rsplit("--send ", 1)[1].strip()
        self.assertEqual(self.run_it("--to", "neon", "--again", "--send", code, "a.py")[2], [])

    def test_the_limit_covers_earlier_runs(self):
        cut = neon(finish="MAX_TOKENS")
        limit = str(ask.worst_cost("neon", "x" * 300) + 0.005)
        self.assertEqual(len(self.send("--to", "neon", "--max-usd", limit, "a.py", replies=[cut])[2]), 1)
        code, _, sent = self.send("--to", "neon", "--max-usd", limit, "--again", "a.py", replies=[neon()])
        self.assertIn("nothing sent", str(code))
        self.assertEqual(sent, [])

    def test_a_rerun_skips_the_incomplete_one(self):
        cut = {"neon": neon(finish="MAX_TOKENS"), "astra": http_error(400)}
        pool = concurrent.futures.ThreadPoolExecutor  # one at a time, so the replies go to the right model
        with mock.patch.object(ask.concurrent.futures, "ThreadPoolExecutor", lambda _: pool(1)):
            self.send("--to", "neon,astra", "a.py", replies=list(cut.values()))
        code, said, sent = self.send("--to", "neon,astra", "a.py", replies=[astra()])
        self.assertIn("1 of 2", str(code))
        self.assertIn("Complete answers:\n  out/gpt", said)
        self.assertEqual(["gemini" in r.full_url or "google" in r.full_url for r in sent], [False])
        code, _, sent = self.send("--to", "neon,astra", "--again", "a.py", replies=[neon()])
        self.assertEqual((code, len(sent), len(self.answers())), (0, 1, 2))

    def test_a_link_shows_where_it_leads(self):
        os.symlink("a.py", "b.py")
        self.assertIn("is really", self.run_it("--to", "neon", "b.py")[1])

    def test_a_diff_takes_no_options(self):
        for diff in ("HEAD -- a.py", "--output=x"):
            with self.assertRaises(SystemExit):
                ask.read_material([], diff)

    def test_no_full_path_goes_out(self):
        self.assertEqual(ask.shown_name(os.path.abspath("a.py")), "a.py")
        self.assertEqual(ask.shown_name("/somewhere/else/b.py"), "b.py")


if __name__ == "__main__":
    unittest.main()
