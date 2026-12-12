package vn.macon;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.UncheckedIOException;
import javax.imageio.ImageIO;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

/** Free stand-in for the AI: pastes the garment onto the photo and labels it clearly as an illustration. */
@Component
@ConditionalOnProperty(name = "app.provider", havingValue = "mock", matchIfMissing = true)
class MockProvider implements TryOnProvider {
    private final AppProps props;

    MockProvider(AppProps props) {
        this.props = props;
    }

    @Override
    public byte[] tryOn(byte[] personJpeg, byte[] garmentImage, TryOnJob.Scope scope, byte[] bottom) throws InterruptedException {
        Thread.sleep(props.mockDelay());
        try {
            BufferedImage person = ImageIO.read(new ByteArrayInputStream(personJpeg));
            BufferedImage garment = ImageIO.read(new ByteArrayInputStream(garmentImage));
            int w = person.getWidth(), h = person.getHeight();
            Graphics2D g = person.createGraphics();
            g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
            g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING, RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
            g.setRenderingHint(RenderingHints.KEY_INTERPOLATION, RenderingHints.VALUE_INTERPOLATION_BILINEAR);

            int gw = w / 3, gh = gw * garment.getHeight() / garment.getWidth(), margin = w / 30;
            gh = Math.min(gh, h / 2);
            if (bottom != null) {
                BufferedImage pants = ImageIO.read(new ByteArrayInputStream(bottom));
                int bh = Math.min(h / 2, gw * pants.getHeight() / pants.getWidth());
                g.drawImage(pants, margin, h - bh - margin, gw, bh, null);
            }
            g.setColor(Color.WHITE);
            g.fillRect(w - gw - margin - 4, h - gh - margin - 4, gw + 8, gh + 8);
            g.drawImage(garment, w - gw - margin, h - gh - margin, gw, gh, null);

            int band = Math.max(28, h / 14);
            g.setColor(new Color(0, 0, 0, 170));
            g.fillRect(0, 0, w, band);
            g.setColor(Color.WHITE);
            g.setFont(new Font(Font.SANS_SERIF, Font.BOLD, band / 2));
            String label = "Kết quả minh họa";
            FontMetrics fm = g.getFontMetrics();
            g.drawString(label, (w - fm.stringWidth(label)) / 2, (band + fm.getAscent() - fm.getDescent()) / 2);
            g.dispose();

            ByteArrayOutputStream out = new ByteArrayOutputStream();
            ImageIO.write(person, "jpg", out);
            return out.toByteArray();
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }
}
