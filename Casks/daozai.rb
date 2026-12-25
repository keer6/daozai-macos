cask "daozai" do
  version "0.6.0"
  sha256 "c4a6da6de983abe2d9f821691e7efb32f221777fa418ae5242ddcff568f22911"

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
