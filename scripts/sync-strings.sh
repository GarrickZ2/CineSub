#!/bin/zsh
# 把代码里的界面文案同步进 Localizable.xcstrings。
# 在 Xcode 里构建会自动同步；用命令行（xcodebuild）构建后跑一下这个脚本。
# 用法：scripts/sync-strings.sh <DerivedData 目录>
set -e
cd "$(dirname "$0")/.."
DD="${1:-$HOME/Library/Developer/Xcode/DerivedData}"
sync() {  # $1 目录名  $2 字符串目录
  local files=($(find "$DD" -name "*.stringsdata" -path "*/$1.build/*"))
  [[ ${#files} -eq 0 ]] && { echo "$1：没找到 .stringsdata，先构建一次"; return 1; }
  local args=()
  for f in $files; do args+=(--stringsdata "$f"); done
  xcrun xcstringstool sync "$2" $args
  echo "$1：已同步 ${#files} 个文件的文案"
}
sync CineSub CineSub/Resources/Localizable.xcstrings
sync CineSubWidget CineSubWidget/Resources/Localizable.xcstrings
