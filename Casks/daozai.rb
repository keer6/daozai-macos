cask "daozai" do
  version "0.6.1"
  sha256 "3829e7be210862748cfa09812ee7c80168e807c80dfe6291d6a5c08201df1deb"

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
