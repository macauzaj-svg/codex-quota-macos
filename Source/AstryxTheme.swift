// Copyright (c) Meta Platforms, Inc. and affiliates.
// Neutral colors with the blue info token as accent, from Astryx (MIT).
// Reference commit: 8c5743ea. Regenerate with Source/sync_theme.py.
import SwiftUI

struct QuotaColors {
    let accent: Color
    let accentMuted: Color
    let backgroundBody: Color
    let backgroundCard: Color
    let border: Color
    let textPrimary: Color
    let textSecondary: Color
    let textDisabled: Color
    let onAccent: Color
    let neutral: Color
    let track: Color
    let textWarning: Color
    let overlayHover: Color
    let overlayPressed: Color
}

enum QuotaTheme {
    static let s1: CGFloat = 6
    static let s2: CGFloat = 12
    static let s3: CGFloat = 18
    static let s4: CGFloat = 24
    static let container: CGFloat = 18
    static let element: CGFloat = 12
    static let elementSm: CGFloat = 36
    static func colors(_ scheme: ColorScheme) -> QuotaColors {
        if scheme == .dark {
            return QuotaColors(
                accent: Color(.sRGB, red: 0.42745098039215684, green: 0.611764705882353, blue: 0.996078431372549, opacity: 1),
                accentMuted: Color(.sRGB, red: 0.42745098039215684, green: 0.611764705882353, blue: 0.996078431372549, opacity: 1).opacity(0.12),
                backgroundBody: Color(.sRGB, red: 0.10588235294117647, green: 0.10588235294117647, blue: 0.10588235294117647, opacity: 1),
                backgroundCard: Color(.sRGB, red: 0.10588235294117647, green: 0.10588235294117647, blue: 0.10588235294117647, opacity: 1),
                border: Color(.sRGB, red: 1, green: 1, blue: 1, opacity: 0.10196078431372549),
                textPrimary: Color(.sRGB, red: 1, green: 1, blue: 1, opacity: 1),
                textSecondary: Color(.sRGB, red: 0.6196078431372549, green: 0.6196078431372549, blue: 0.6196078431372549, opacity: 1),
                textDisabled: Color(.sRGB, red: 0.3215686274509804, green: 0.3215686274509804, blue: 0.3215686274509804, opacity: 1),
                onAccent: Color(.sRGB, red: 0.06666666666666667, green: 0.06666666666666667, blue: 0.06666666666666667, opacity: 1),
                neutral: Color(.sRGB, red: 1, green: 1, blue: 1, opacity: 0.10196078431372549),
                track: Color(.sRGB, red: 0.35294117647058826, green: 0.3686274509803922, blue: 0.4, opacity: 1),
                textWarning: Color(.sRGB, red: 0.9333333333333333, green: 0.7686274509803922, blue: 0.2823529411764706, opacity: 1),
                overlayHover: Color(.sRGB, red: 1, green: 1, blue: 1, opacity: 0.050980392156862744),
                overlayPressed: Color(.sRGB, red: 1, green: 1, blue: 1, opacity: 0.10196078431372549)
            )
        } else {
            return QuotaColors(
                accent: Color(.sRGB, red: 0, green: 0.4549019607843137, blue: 0.8862745098039215, opacity: 1),
                accentMuted: Color(.sRGB, red: 0, green: 0.4549019607843137, blue: 0.8862745098039215, opacity: 1).opacity(0.12),
                backgroundBody: Color(.sRGB, red: 0.9450980392156862, green: 0.9450980392156862, blue: 0.9450980392156862, opacity: 1),
                backgroundCard: Color(.sRGB, red: 1, green: 1, blue: 1, opacity: 1),
                border: Color(.sRGB, red: 0, green: 0, blue: 0, opacity: 0.0784313725490196),
                textPrimary: Color(.sRGB, red: 0, green: 0, blue: 0, opacity: 1),
                textSecondary: Color(.sRGB, red: 0.2784313725490196, green: 0.2784313725490196, blue: 0.2784313725490196, opacity: 1),
                textDisabled: Color(.sRGB, red: 0.5686274509803921, green: 0.5686274509803921, blue: 0.5686274509803921, opacity: 1),
                onAccent: Color(.sRGB, red: 1, green: 1, blue: 1, opacity: 1),
                neutral: Color(.sRGB, red: 0, green: 0, blue: 0, opacity: 0.058823529411764705),
                track: Color(.sRGB, red: 0.8, green: 0.8274509803921568, blue: 0.8588235294117647, opacity: 1),
                textWarning: Color(.sRGB, red: 0.5137254901960784, green: 0.403921568627451, blue: 0, opacity: 1),
                overlayHover: Color(.sRGB, red: 0, green: 0, blue: 0, opacity: 0.050980392156862744),
                overlayPressed: Color(.sRGB, red: 0, green: 0, blue: 0, opacity: 0.10196078431372549)
            )
        }
    }
}
