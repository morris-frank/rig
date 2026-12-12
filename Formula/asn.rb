# Tap: brew tap morris-frank/rig https://github.com/morris-frank/rig
# HEAD-only on purpose: no release tarballs to cut, `brew upgrade --fetch-HEAD` pulls main.
class Asn < Formula
  desc "Mirror bank transactions from Lunch Flow, tag them with an LLM, walk the budget on screen"
  homepage "https://github.com/morris-frank/rig/tree/main/tools/asn"
  head "https://github.com/morris-frank/rig.git", branch: "main"
  license "MIT"

  depends_on "bun" => :build
  depends_on "jq"

  # The screen is Bun + OpenTUI from the repo's workspace, compiled to one binary (OpenTUI's
  # native library embedded) that the script execs from libexec on a bare `asn`.
  def install
    system "bun", "install", "--frozen-lockfile"
    system "bun", "build", "tools/asn/tui/src/main.ts", "--compile", "--outfile", libexec/"asn-ui"
    bin.install "tools/asn/asn"
  end

  test do
    assert_match "Usage", shell_output("#{bin}/asn --help 2>&1")
    assert_match "budget on screen", shell_output("#{libexec}/asn-ui --help")
  end
end
