// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "nb_navigation_flutter",
    platforms: [
        .iOS("13.0")
    ],
    products: [
        .library(name: "nb-navigation-flutter", targets: ["nb_navigation_flutter"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
        .package(
            url: "https://github.com/nextbillion-ai/maps-ios-distribution",
            exact: "2.4.0"
        ),
        .package(
            url: "https://github.com/nextbillion-ai/navigation-ios-distribution",
            exact: "4.2.0"
        )
    ],
    targets: [
        .target(
            name: "nb_navigation_flutter",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                .product(name: "Nbmap", package: "maps-ios-distribution"),
                .product(name: "NbmapNavigation", package: "navigation-ios-distribution")
            ]
        )
    ]
)
