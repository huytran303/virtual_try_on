package vn.macon;

import jakarta.persistence.*;

@Entity
@Table(name = "garments")
class Garment {
    enum Category { TSHIRT, SHIRT, POLO, MEN_OUTFIT, WOMEN_OUTFIT;
        boolean isOutfit() { return this == MEN_OUTFIT || this == WOMEN_OUTFIT; }
    }

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    Long id;

    @Column(nullable = false)
    String name;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 16)
    Category category;

    /** File name under classpath:/static/garments/. */
    @Column(nullable = false)
    String imageFile;

    @Column(nullable = false)
    boolean active = true;

    /** Nullable: rows created before these columns existed get them from the seed runner, or stay empty. */
    @Column(length = 1000)
    String description;

    String material;

    Garment() {}

    Garment(String name, Category category, String imageFile) {
        this.name = name;
        this.category = category;
        this.imageFile = imageFile;
    }

    Garment(String name, Category category, String imageFile, String description, String material) {
        this(name, category, imageFile);
        this.description = description;
        this.material = material;
    }

    record Dto(Long id, String name, Category category, String imageUrl, String description, String material) {}

    Dto dto() {
        return new Dto(id, name, category, "/garments/" + imageFile, description, material);
    }
}
