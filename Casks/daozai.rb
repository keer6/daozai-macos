cask "daozai" do
  version "0.5.2"
  sha256 "c66d76c1e46459e15c55637a49391ea7e80a1f41909cc798f79782369b7ba061"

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
