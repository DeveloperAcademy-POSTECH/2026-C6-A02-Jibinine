#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/../.." && pwd)"
check_directory="$(mktemp -d)"
trap 'rm -rf "$check_directory"' EXIT
cd "$project_root"
cp Tests/Home/HomeCharacterMotionChecks.swift "$check_directory/main.swift"
xcrun --sdk macosx swiftc \
    BookPizza/Sources/Models/Book.swift \
    BookPizza/Sources/Models/BookLanguage.swift \
    BookPizza/Sources/Models/ParticipantColor.swift \
    BookPizza/Sources/Features/Creation/ToppingSelection/RoomCardCharacter.swift \
    BookPizza/Sources/Features/Home/Models/HomeCharacterContent.swift \
    BookPizza/Sources/Features/Home/Models/HomeCharacterGeometry.swift \
    BookPizza/Sources/Features/Home/Models/HomeCharacterPhysics.swift \
    BookPizza/Sources/Features/Home/Models/HomeRecommendationLayout.swift \
    "$check_directory/main.swift" -o "$check_directory/check"
"$check_directory/check"
