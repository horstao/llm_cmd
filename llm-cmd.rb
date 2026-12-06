class LlmCmd < Formula
  desc "Turn natural language into shell commands using Claude"
  homepage "https://github.com/YOUR_USERNAME/llm_cmd"
  url "https://github.com/YOUR_USERNAME/llm_cmd/archive/refs/tags/v0.1.0.tar.gz"
  sha256 "PUT_THE_SHA256_HERE"
  license "MIT"

  depends_on "jq"
  uses_from_macos "curl"

  def install
    bin.install "llm_cmd"
    bin.install "llm_ask"
  end

  test do
    assert_match "Usage:", shell_output("#{bin}/llm_cmd --help")
    assert_match "Usage:", shell_output("#{bin}/llm_ask --help")
  end
end
