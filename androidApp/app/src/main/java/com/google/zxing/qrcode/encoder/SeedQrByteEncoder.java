package com.google.zxing.qrcode.encoder;

import com.google.zxing.WriterException;
import com.google.zxing.common.BitArray;
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel;
import com.google.zxing.qrcode.decoder.Mode;
import com.google.zxing.qrcode.decoder.Version;

/** Uses the pinned ZXing encoder internals to force BYTE mode without a text charset or ECI. */
public final class SeedQrByteEncoder {
    private SeedQrByteEncoder() { }

    public static ByteMatrix encode(byte[] entropy) throws WriterException {
        if (entropy.length != 16 && entropy.length != 32) {
            throw new IllegalArgumentException("CompactSeedQR requires 16 or 32 bytes.");
        }
        Version version = Version.getVersionForNumber(entropy.length == 16 ? 1 : 2);
        ErrorCorrectionLevel level = ErrorCorrectionLevel.L;
        Version.ECBlocks blocks = version.getECBlocksForLevel(level);
        int dataBytes = version.getTotalCodewords() - blocks.getTotalECCodewords();
        BitArray bits = new BitArray();
        Encoder.appendModeInfo(Mode.BYTE, bits);
        Encoder.appendLengthInfo(entropy.length, version, Mode.BYTE, bits);
        for (byte value : entropy) bits.appendBits(value & 255, 8);
        Encoder.terminateBits(dataBytes, bits);
        BitArray encoded = Encoder.interleaveWithECBytes(bits, version.getTotalCodewords(), dataBytes, blocks.getNumBlocks());
        ByteMatrix matrix = new ByteMatrix(version.getDimensionForVersion(), version.getDimensionForVersion());
        // Every mask is valid; a fixed mask keeps the binary format deterministic.
        MatrixUtil.buildMatrix(encoded, level, version, 0, matrix);
        return matrix;
    }
}
