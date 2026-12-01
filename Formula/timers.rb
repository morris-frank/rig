# This repo is its own tap: brew tap morris-frank/timers https://github.com/morris-frank/timers
# HEAD-only on purpose: no release tarballs to cut, `brew upgrade --fetch-HEAD` pulls main.
class Timers < Formula
  desc "Your launchd agents and crontab in one fzf list; timings typed in plain words"
  homepage "https://github.com/morris-frank/timers"
  head "https://github.com/morris-frank/timers.git", branch: "main"
  license "MIT"

  # The script is PEP 723 with no dependencies: uv resolves its Python on first run.
  depends_on "fzf"
  depends_on "llm"
  depends_on :macos
  depends_on "uv"

  def install
    bin.install "timers.py" => "timers"
  end

  test do
    assert_match "timers", shell_output("#{bin}/timers --help")
  end
end
