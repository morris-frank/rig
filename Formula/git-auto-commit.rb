# Tap: brew tap morris-frank/rig https://github.com/morris-frank/rig
# HEAD-only on purpose: no release tarballs to cut, `brew upgrade --fetch-HEAD` pulls main.
class GitAutoCommit < Formula
  desc "Commit with a Conventional Commit message written by llm from the staged diff"
  homepage "https://github.com/morris-frank/rig/tree/main/tools/git-auto-commit"
  head "https://github.com/morris-frank/rig.git", branch: "main"
  license "MIT"

  depends_on "llm"

  def install
    bin.install "tools/git-auto-commit/git-auto-commit.sh" => "git-auto-commit"
  end

  test do
    assert_match "Usage", shell_output("#{bin}/git-auto-commit --help 2>&1")
  end
end
