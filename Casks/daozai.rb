cask "daozai" do
  version "0.3.0"
  sha256 "14db497742a0ca2dccc4a5be838f383f0fb43d0f7b99355b86507a54473574a7"

  url "https://github.com/keer6/daozai-macos/releases/download/v#{version}/Daozai-v#{version}-macos-universal.dmg"
  name "岛仔 Daozai for macOS"
  desc "Native Swift/SwiftUI macOS Dynamic Island widget inspired by xiaotang-daozai"
  homepage "https://github.com/keer6/daozai-macos"

  depends_on macos: ">= :sonoma"

  app "Daozai.app"

  zap trash: [
    "~/Library/Application Support/Daozai",
  ]
end
