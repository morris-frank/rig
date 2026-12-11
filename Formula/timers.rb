# Tap: brew tap morris-frank/rig https://github.com/morris-frank/rig
# HEAD-only on purpose: no release tarballs to cut, `brew upgrade --fetch-HEAD` pulls main.
class Timers < Formula
  desc "Your launchd agents and crontab in one list; timings typed in plain words"
  homepage "https://github.com/morris-frank/rig/tree/main/tools/timers"
  head "https://github.com/morris-frank/rig.git", branch: "main"
  license "MIT"

  depends_on "bun"
  depends_on "llm"
  depends_on :macos

  def install
    (libexec/"tools").install "tools/tui-kit", "tools/timers"
    (libexec/"package.json").write <<~JSON
      { "name": "rig-timers", "private": true, "workspaces": ["tools/tui-kit", "tools/timers"] }
    JSON
    cd(libexec) { system Formula["bun"].opt_bin/"bun", "install", "--production" }
    (bin/"timers").write <<~SH
      #!/bin/bash
      exec "#{Formula["bun"].opt_bin}/bun" --no-env-file "#{libexec}/tools/timers/src/main.ts" "$@"
    SH
  end

  test do
    assert_match "Usage", shell_output("#{bin}/timers --help")
  end
end
