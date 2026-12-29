//
//  FeaturesNamespace.swift
//  boringNotch
//
//  Root namespace for modular GravityNotch features placed under boringNotch/Features/<Submodule>/.
//  Files added anywhere under boringNotch/Features/ are automatically compiled into the
//  boringNotch target via its Xcode 16 PBXFileSystemSynchronizedRootGroup.
//

import Foundation

/// Namespace root for modular feature submodules living under `boringNotch/Features/`.
public enum GravityNotchFeatures {
    /// Directory name of the synchronized features root group.
    public static let rootGroupName = "Features"

    /// Canonical feature bundle namespace prefix.
    public static let namespaceIdentifier = "theboringteam.boringnotch.features"
}
