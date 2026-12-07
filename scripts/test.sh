#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/checks
clang -std=c11 -Wall -Wextra -Werror -I Sources/SMCBridge/include \
    -c Sources/SMCBridge/SMCBridge.c -o .build/checks/SMCBridge.o
swiftc -swift-version 5 -I Sources/SMCBridge/include \
    Sources/MacFanBar/Control.swift Sources/MacFanBar/ControllerService.swift \
    Sources/MacFanBar/FanViewModel.swift \
    Tests/SwiftTests.swift Tests/TransportTests.swift Tests/ViewModelTests.swift .build/checks/SMCBridge.o \
    -framework IOKit -framework CoreFoundation -framework ServiceManagement -o .build/checks/swift-tests
.build/checks/swift-tests
clang++ -std=c++17 -Wall -Wextra -Werror -fsanitize=address,undefined \
    Tests/firmware_tests.cpp -o .build/checks/firmware-tests
.build/checks/firmware-tests
