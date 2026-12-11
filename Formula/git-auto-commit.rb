# Tap: brew tap morris-frank/rig https://github.com/morris-frank/rig
# HEAD-only on purpose: no release tarballs to cut, `brew upgrade --fetch-HEAD` pulls main.
class GitAutoCommit < Formula
  desc "Run the hooks, have llm write a Conventional Commit message, commit and push"
  homepage "https://github.com/morris-frank/rig/tree/main/tools/git-auto-commit"
  head "https://github.com/morris-frank/rig.git", branch: "main"
  license "MIT"

  depends_on "bun"
  depends_on "llm"

  def install
    (libexec/"tools").install "tools/tui-kit", "tools/git-auto-commit"
    (libexec/"package.json").write <<~JSON
      { "name": "rig-git-auto-commit", "private": true, "workspaces": ["tools/tui-kit", "tools/git-auto-commit"] }
    JSON
    cd(libexec) { system Formula["bun"].opt_bin/"bun", "install", "--production" }
    # --no-env-file: bun would otherwise load the cwd's .env; the tool sources the repo root's itself
    (bin/"git-auto-commit").write <<~SH
      #!/bin/bash
      exec "#{Formula["bun"].opt_bin}/bun" --no-env-file "#{libexec}/tools/git-auto-commit/src/main.ts" "$@"
    SH
  end

  test do
    assert_match "Usage", shell_output("#{bin}/git-auto-commit --help")
  end
end
