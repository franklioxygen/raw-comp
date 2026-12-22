import CoreImage

extension CIImage {
    /// Collapses the image to gray using the given channel weights.
    func weightedGray(red: CGFloat, green: CGFloat, blue: CGFloat) -> CIImage {
        // Each CIColorMatrix vector is the dot product that produces one *output* channel,
        // so a neutral result needs the same weights in all three.
        let weights = CIVector(x: red, y: green, z: blue, w: 0)
        return applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": weights,
            "inputGVector": weights,
            "inputBVector": weights,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
        ])
    }

    /// Multiplies RGB by `factor` and adds `bias`, leaving alpha alone.
    func scaledRGB(by factor: CGFloat, bias: CGFloat = 0) -> CIImage {
        applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: factor, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: factor, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: factor, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: bias, y: bias, z: bias, w: 0),
        ])
    }

    /// Keeps only the selected channels; the others become 0.
    func keepingChannels(red: Bool, green: Bool, blue: Bool) -> CIImage {
        applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: red ? 1 : 0, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: green ? 1 : 0, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: blue ? 1 : 0, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
        ])
    }
}
