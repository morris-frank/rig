# Tap: brew tap morris-frank/rig https://github.com/morris-frank/rig
# HEAD-only on purpose: no release tarballs to cut, `brew upgrade --fetch-HEAD` pulls main.
class GitPrune < Formula
  desc "Prune local branches and worktrees whose pull requests are merged or closed"
  homepage "https://github.com/morris-frank/rig/tree/main/tools/git-prune"
  head "https://github.com/morris-frank/rig.git", branch: "main"
  license "MIT"

  depends_on "bun"
  depends_on "gh"

  def install
    (libexec/"tools").install "tools/tui-kit", "tools/git-prune"
    (libexec/"package.json").write <<~JSON
      { "name": "rig-git-prune", "private": true, "workspaces": ["tools/tui-kit", "tools/git-prune"] }
    JSON
    cd(libexec) { system Formula["bun"].opt_bin/"bun", "install", "--production" }
    (bin/"git-prune").write <<~SH
      #!/bin/bash
      exec "#{Formula["bun"].opt_bin}/bun" --no-env-file "#{libexec}/tools/git-prune/src/main.ts" "$@"
    SH
  end

  test do
    assert_match "Usage", shell_output("#{bin}/git-prune --help")
  end
end
