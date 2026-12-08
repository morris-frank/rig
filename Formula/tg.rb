# Tap: brew tap morris-frank/rig https://github.com/morris-frank/rig
# HEAD-only on purpose: no release tarballs to cut, `brew upgrade --fetch-HEAD` pulls main.
class Tg < Formula
  desc "Post a message, file or audio to Telegram from the shell"
  homepage "https://github.com/morris-frank/rig/tree/main/tools/tg"
  head "https://github.com/morris-frank/rig.git", branch: "main"
  license "MIT"

  depends_on "jq"

  def install
    bin.install "tools/tg/tg"
  end

  test do
    assert_match "Usage", shell_output("#{bin}/tg --help 2>&1")
  end
end
