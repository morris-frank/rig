# Tap: brew tap morris-frank/rig https://github.com/morris-frank/rig
# HEAD-only on purpose: no release tarballs to cut, `brew upgrade --fetch-HEAD` pulls main.
class GitPrune < Formula
  desc "Prune local branches and worktrees whose pull requests are merged or closed"
  homepage "https://github.com/morris-frank/rig/tree/main/tools/git-prune"
  head "https://github.com/morris-frank/rig.git", branch: "main"
  license "MIT"

  depends_on "gh"
  depends_on "jq"

  def install
    bin.install "tools/git-prune/git-prune.sh" => "git-prune"
  end

  test do
    assert_match "Usage", shell_output("#{bin}/git-prune --help 2>&1")
  end
end
