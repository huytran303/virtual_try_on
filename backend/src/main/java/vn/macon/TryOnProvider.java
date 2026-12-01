package vn.macon;

/** Turns a person photo and a garment photo (both JPEG bytes) into a try-on image. */
interface TryOnProvider {
    byte[] tryOn(byte[] personJpeg, byte[] garmentImage) throws InterruptedException;

    /** Failure with an API error code that is stored on the job and shown to the user. */
    class ProviderException extends RuntimeException {
        final String code;

        ProviderException(String code) {
            super(code);
            this.code = code;
        }
    }
}
