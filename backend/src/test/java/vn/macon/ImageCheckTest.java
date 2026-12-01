package vn.macon;

import static org.junit.jupiter.api.Assertions.*;
import static vn.macon.TestImages.*;

import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import javax.imageio.ImageIO;
import org.junit.jupiter.api.Test;

class ImageCheckTest {
    private static final ImageCheck DEFAULTS = new ImageCheck(10_485_760, 256, 6000);

    private static String codeOf(ImageCheck check, byte[] raw) {
        return assertThrows(ApiException.class, () -> check.normalize(raw)).code;
    }

    private static BufferedImage decode(byte[] jpeg) throws Exception {
        return ImageIO.read(new ByteArrayInputStream(jpeg));
    }

    @Test
    void fileSizeLimitIsInclusive() {
        byte[] raw = jpeg(300, 300);
        assertEquals("IMAGE_TOO_LARGE", codeOf(new ImageCheck(raw.length - 1, 256, 6000), raw)); // 1 byte over
        assertNotNull(new ImageCheck(raw.length, 256, 6000).normalize(raw)); // exactly at the limit
        assertNotNull(new ImageCheck(raw.length + 1, 256, 6000).normalize(raw)); // 1 byte under
    }

    @Test
    void shortSideMinimumIsInclusive() {
        assertEquals("IMAGE_TOO_SMALL", codeOf(DEFAULTS, jpeg(255, 400)));
        assertEquals("IMAGE_TOO_SMALL", codeOf(DEFAULTS, jpeg(400, 255)));
        assertNotNull(DEFAULTS.normalize(jpeg(256, 400)));
        assertNotNull(DEFAULTS.normalize(jpeg(257, 400)));
    }

    @Test
    void longSideMaximumIsInclusive() {
        assertNotNull(DEFAULTS.normalize(jpeg(5999, 256)));
        assertNotNull(DEFAULTS.normalize(jpeg(6000, 256)));
        assertEquals("IMAGE_DIMENSIONS_TOO_LARGE", codeOf(DEFAULTS, jpeg(6001, 256)));
        assertEquals("IMAGE_DIMENSIONS_TOO_LARGE", codeOf(DEFAULTS, jpeg(256, 6001)));
    }

    @Test
    void rejectsEmptyMislabelledHeicAndCorruptFiles() {
        assertEquals("IMAGE_EMPTY", codeOf(DEFAULTS, new byte[0]));
        // Content decides, not the ".jpg" name the client sent.
        assertEquals("IMAGE_FORMAT_UNSUPPORTED", codeOf(DEFAULTS, "not really a jpeg".getBytes(StandardCharsets.UTF_8)));
        byte[] heic = {0, 0, 0, 24, 'f', 't', 'y', 'p', 'h', 'e', 'i', 'c', 0, 0, 0, 0};
        assertEquals("HEIC_NOT_SUPPORTED", codeOf(DEFAULTS, heic));
        assertEquals("IMAGE_CORRUPT", codeOf(DEFAULTS, Arrays.copyOf(jpeg(300, 300), 100)));
        byte[] png = image("png", 300, 300);
        assertEquals("IMAGE_CORRUPT", codeOf(DEFAULTS, Arrays.copyOf(png, png.length / 2)));
    }

    @Test
    void acceptsPngAndOutputsJpeg() throws Exception {
        byte[] out = DEFAULTS.normalize(image("png", 300, 400));
        assertEquals(0xFF, out[0] & 0xFF);
        assertEquals(0xD8, out[1] & 0xFF);
        assertEquals(300, decode(out).getWidth());
    }

    @Test
    void appliesExifRotationAndDropsMetadata() throws Exception {
        byte[] rotated = withExifOrientation(jpeg(400, 300), 6); // stored landscape, meant to be shown rotated 90° clockwise
        assertEquals(6, ImageCheck.exifOrientation(rotated));
        byte[] out = DEFAULTS.normalize(rotated);
        BufferedImage img = decode(out);
        assertEquals(300, img.getWidth());
        assertEquals(400, img.getHeight());
        // The red left half ends up on top after a clockwise quarter turn.
        assertTrue(((img.getRGB(150, 100) >> 16) & 0xFF) > 200, "top should be red");
        assertTrue((img.getRGB(150, 300) & 0xFF) > 200, "bottom should be blue");
        assertEquals(1, ImageCheck.exifOrientation(out));
    }

    @Test
    void downscalesLargePhotos() throws Exception {
        BufferedImage img = decode(DEFAULTS.normalize(jpeg(3000, 2000)));
        assertEquals(1536, img.getWidth());
        assertEquals(1024, img.getHeight());
    }
}
