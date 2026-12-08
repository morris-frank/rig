# This repo is its own tap: brew tap morris-frank/tg https://github.com/morris-frank/tg
# HEAD-only on purpose: no release tarballs to cut, `brew upgrade --fetch-HEAD` pulls main.
class Tg < Formula
  desc "Post a message, file or audio to Telegram from the shell"
  homepage "https://github.com/morris-frank/tg"
  head "https://github.com/morris-frank/tg.git", branch: "main"
  license "MIT"

  depends_on "jq"

  def install
    bin.install "tg"
  end

  test do
    assert_match "Usage", shell_output("#{bin}/tg --help 2>&1")
  end
end
