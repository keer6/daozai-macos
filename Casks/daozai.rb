cask "daozai" do
  version "0.2.0"
  sha256 "b9983ef2345c9c20d6f72e33c637ba6c23b899036ba7e5332d480a710c0cc7d6"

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
