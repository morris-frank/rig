# Tap: brew tap morris-frank/rig https://github.com/morris-frank/rig
# HEAD-only on purpose: no release tarballs to cut, `brew upgrade --fetch-HEAD` pulls main.
class Asn < Formula
  desc "Mirror bank transactions from Lunch Flow locally and tag them with an LLM"
  homepage "https://github.com/morris-frank/rig/tree/main/tools/asn"
  head "https://github.com/morris-frank/rig.git", branch: "main"
  license "MIT"

  depends_on "jq"

  def install
    bin.install "tools/asn/asn"
  end

  test do
    assert_match "Usage", shell_output("#{bin}/asn --help 2>&1")
  end
end
