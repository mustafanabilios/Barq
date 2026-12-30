# Barq's browser server on Linux

The Macs of GitHub are often busy for an hour. This runs the iPhone's real `WebServer.swift`, `HTTP.swift` and `ZipStream.swift` on Linux:
`Network.swift` and `Security.swift` imitate the few parts of Apple's frameworks they use, `shim.swift` stands in for the rest of Barq.

Needs a Swift toolchain (the one of github.com/swiftwasm/swift 5.10 compiles for Linux too). Then:

    swiftc -O -emit-module -emit-library -module-name Network -o libNetwork.so Network.swift      # the same for Security
    swiftc -O -I. -L. -lNetwork -lSecurity -Xlinker -rpath -Xlinker "$PWD" -o server main.swift shim.swift ../../Barq/Core/Outbox.swift ../../Barq/Web/{HTTP,ZipStream,WebServer}.swift
    cp ../../Barq/Resources/index.html . && ./server <folder with files> <folder for what arrives>
    python3 ../web_test.py <address> <key> <folder with files> <pictures> chrome zip folder up

`node cutter.mjs <port> <to port> <every ms> <pause ms>` in between is a network that keeps breaking.
It only proves the logic. Real Macs (`interop/web.sh`) and a real iPhone have the last word.
