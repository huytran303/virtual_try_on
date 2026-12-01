package vn.macon;

import java.awt.Color;
import java.awt.Graphics2D;
import java.awt.RenderingHints;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.Set;
import javax.imageio.ImageIO;
import javax.imageio.ImageReader;
import javax.imageio.stream.ImageInputStream;
import org.springframework.http.HttpStatus;

/**
 * Validates an uploaded photo by its content (never by file name or declared type) and re-encodes it as an
 * upright JPEG. Re-encoding also strips EXIF metadata such as GPS before anything is stored or sent out.
 */
class ImageCheck {
    static final int OUTPUT_MAX_SIDE = 1536;
    private static final Set<String> HEIF_BRANDS = Set.of("heic", "heix", "hevc", "hevx", "heim", "heis", "mif1", "msf1");

    private final long maxBytes;
    private final int minSide;
    private final int maxSide;

    ImageCheck(long maxBytes, int minSide, int maxSide) {
        this.maxBytes = maxBytes;
        this.minSide = minSide;
        this.maxSide = maxSide;
    }

    byte[] normalize(byte[] raw) {
        if (raw.length == 0) throw bad(HttpStatus.BAD_REQUEST, "IMAGE_EMPTY");
        if (raw.length > maxBytes) throw bad(HttpStatus.CONTENT_TOO_LARGE, "IMAGE_TOO_LARGE");
        String format = sniff(raw);

        BufferedImage image;
        try (ImageInputStream in = ImageIO.createImageInputStream(new ByteArrayInputStream(raw))) {
            ImageReader reader = ImageIO.getImageReadersByFormatName(format).next();
            try {
                reader.setInput(in);
                // Check the header dimensions before decoding pixels so a tiny file cannot claim a huge canvas.
                int width = reader.getWidth(0);
                int height = reader.getHeight(0);
                if (Math.min(width, height) < minSide) throw bad(HttpStatus.BAD_REQUEST, "IMAGE_TOO_SMALL");
                if (Math.max(width, height) > maxSide) throw bad(HttpStatus.BAD_REQUEST, "IMAGE_DIMENSIONS_TOO_LARGE");
                image = reader.read(0);
            } finally {
                reader.dispose();
            }
        } catch (IOException | RuntimeException e) {
            if (e instanceof ApiException api) throw api;
            throw bad(HttpStatus.BAD_REQUEST, "IMAGE_CORRUPT");
        }
        return encode(image, format.equals("jpeg") ? exifOrientation(raw) : 1);
    }

    private static String sniff(byte[] d) {
        if (d.length >= 3 && (d[0] & 0xFF) == 0xFF && (d[1] & 0xFF) == 0xD8 && (d[2] & 0xFF) == 0xFF) return "jpeg";
        if (d.length >= 8 && (d[0] & 0xFF) == 0x89 && d[1] == 'P' && d[2] == 'N' && d[3] == 'G') return "png";
        if (d.length >= 12 && new String(d, 4, 4, StandardCharsets.ISO_8859_1).equals("ftyp")
                && HEIF_BRANDS.contains(new String(d, 8, 4, StandardCharsets.ISO_8859_1))) {
            throw bad(HttpStatus.UNSUPPORTED_MEDIA_TYPE, "HEIC_NOT_SUPPORTED");
        }
        throw bad(HttpStatus.UNSUPPORTED_MEDIA_TYPE, "IMAGE_FORMAT_UNSUPPORTED");
    }

    private static byte[] encode(BufferedImage src, int orientation) {
        // ponytail: handles the rotations phone cameras write (3, 6, 8); mirrored orientations (2, 4, 5, 7)
        // are left as-is. Switch to a metadata library if mirrored uploads ever show up.
        int turns = switch (orientation) { case 6 -> 1; case 3 -> 2; case 8 -> 3; default -> 0; };
        int srcW = src.getWidth(), srcH = src.getHeight();
        double scale = Math.min(1.0, (double) OUTPUT_MAX_SIDE / Math.max(srcW, srcH));
        int w = Math.max(1, (int) Math.round((turns % 2 == 0 ? srcW : srcH) * scale));
        int h = Math.max(1, (int) Math.round((turns % 2 == 0 ? srcH : srcW) * scale));
        BufferedImage out = new BufferedImage(w, h, BufferedImage.TYPE_INT_RGB);
        Graphics2D g = out.createGraphics();
        g.setColor(Color.WHITE); // JPEG has no alpha; flatten transparent PNGs onto white
        g.fillRect(0, 0, w, h);
        g.setRenderingHint(RenderingHints.KEY_INTERPOLATION, RenderingHints.VALUE_INTERPOLATION_BILINEAR);
        g.translate(w / 2.0, h / 2.0);
        g.rotate(turns * Math.PI / 2);
        g.scale(scale, scale);
        g.drawImage(src, -srcW / 2, -srcH / 2, null);
        g.dispose();
        try {
            ByteArrayOutputStream bytes = new ByteArrayOutputStream();
            ImageIO.write(out, "jpg", bytes);
            return bytes.toByteArray();
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    /** Reads the EXIF orientation tag (0x0112) from a JPEG; returns 1 (upright) when absent or unreadable. */
    static int exifOrientation(byte[] d) {
        try {
            int i = 2;
            while (i + 4 < d.length && (d[i] & 0xFF) == 0xFF) {
                int marker = d[i + 1] & 0xFF;
                if (marker == 0xDA) break; // start of scan: no more metadata segments
                if (marker == 0xE1 && new String(d, i + 4, 4, StandardCharsets.ISO_8859_1).equals("Exif")) {
                    int tiff = i + 10;
                    boolean little = d[tiff] == 'I';
                    int ifd = tiff + (int) num(d, tiff + 4, 4, little);
                    int entries = (int) num(d, ifd, 2, little);
                    for (int k = 0; k < entries; k++) {
                        int entry = ifd + 2 + 12 * k;
                        if (num(d, entry, 2, little) == 0x0112) return (int) num(d, entry + 8, 2, little);
                    }
                    return 1;
                }
                i += 2 + (int) num(d, i + 2, 2, false);
            }
        } catch (RuntimeException ignored) {
            // malformed EXIF: treat as upright
        }
        return 1;
    }

    private static long num(byte[] d, int offset, int length, boolean little) {
        long value = 0;
        for (int k = 0; k < length; k++) {
            value = (value << 8) | (d[offset + (little ? length - 1 - k : k)] & 0xFF);
        }
        return value;
    }

    private static ApiException bad(HttpStatus status, String code) {
        return new ApiException(status, code);
    }
}
