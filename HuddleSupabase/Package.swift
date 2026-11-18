// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "HuddleSupabase",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "HuddleSupabase", targets: ["HuddleSupabase"])
    ],
    dependencies: [
        .package(url: "https://github.com/supabase/supabase-swift.git", from: "2.55.0")
    ],
    targets: [
        .target(
            name: "HuddleSupabase",
            dependencies: [
                .product(name: "Supabase", package: "supabase-swift")
            ]
        )
    ]
)
