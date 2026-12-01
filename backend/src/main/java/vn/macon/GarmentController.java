package vn.macon;

import java.util.List;
import org.springframework.boot.CommandLineRunner;
import org.springframework.context.annotation.Bean;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import vn.macon.Garment.Category;

@RestController
class GarmentController {
    private final GarmentRepo garments;

    GarmentController(GarmentRepo garments) {
        this.garments = garments;
    }

    @GetMapping("/api/garments")
    List<Garment.Dto> list(@RequestParam(required = false) String category) {
        if (category == null || category.isBlank()) {
            return garments.findByActiveTrueOrderById().stream().map(Garment::dto).toList();
        }
        Category parsed;
        try {
            parsed = Category.valueOf(category);
        } catch (IllegalArgumentException e) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "CATEGORY_INVALID");
        }
        return garments.findByActiveTrueAndCategoryOrderById(parsed).stream().map(Garment::dto).toList();
    }

    private static final String COTTON = "100% cotton";
    private static final String PIQUE = "Cotton pique (65% cotton, 35% polyester)";
    private static final String SHIRTING = "Cotton pha (60% cotton, 40% polyester)";

    /** Sample catalog prepared by the team; images are placeholders under static/garments. */
    static final List<Garment> SEED = List.of(
            new Garment("Áo thun trắng basic", Category.TSHIRT, "tee-white.jpg",
                    "Áo thun trơn cổ tròn, form suông vừa người. Dễ phối với quần jean hoặc kaki.", COTTON),
            new Garment("Áo thun đen cổ tròn", Category.TSHIRT, "tee-black.jpg",
                    "Áo thun đen cổ tròn, form regular, hợp đi học và đi chơi hằng ngày.", COTTON),
            new Garment("Áo thun xanh navy", Category.TSHIRT, "tee-navy.jpg",
                    "Áo thun xanh navy cổ tròn, màu trầm dễ mặc, ít lộ vết bẩn.", COTTON),
            new Garment("Sơ mi trắng công sở", Category.SHIRT, "shirt-white.jpg",
                    "Sơ mi trắng tay dài cổ đức, form slim, phù hợp đi làm và phỏng vấn.", SHIRTING),
            new Garment("Sơ mi xanh nhạt", Category.SHIRT, "shirt-blue.jpg",
                    "Sơ mi xanh nhạt tay dài, màu sáng nhẹ nhàng cho môi trường văn phòng.", SHIRTING),
            new Garment("Sơ mi hồng nhạt", Category.SHIRT, "shirt-pink.jpg",
                    "Sơ mi hồng pastel tay dài, tạo điểm nhấn trẻ trung khi phối với quần tối màu.", SHIRTING),
            new Garment("Polo xanh rêu", Category.POLO, "polo-green.jpg",
                    "Áo polo xanh rêu cổ bẻ có nẹp cúc, lịch sự mà vẫn thoải mái.", PIQUE),
            new Garment("Polo đỏ đô", Category.POLO, "polo-burgundy.jpg",
                    "Áo polo đỏ đô cổ bẻ, màu ấm nổi bật, hợp dịp gặp gỡ cuối tuần.", PIQUE),
            new Garment("Polo xám", Category.POLO, "polo-gray.jpg",
                    "Áo polo xám trung tính cổ bẻ, dễ phối với hầu hết quần áo.", PIQUE));

    @Bean
    CommandLineRunner seedGarments() {
        return args -> {
            if (garments.count() == 0) {
                garments.saveAll(SEED.stream()
                        .map(s -> new Garment(s.name, s.category, s.imageFile, s.description, s.material)).toList());
                return;
            }
            // Databases created before description/material existed: fill the empty columns of seeded rows.
            for (Garment g : garments.findAll()) {
                if (g.description != null) continue;
                SEED.stream().filter(s -> s.imageFile.equals(g.imageFile)).findFirst().ifPresent(s -> {
                    g.description = s.description;
                    g.material = s.material;
                    garments.save(g);
                });
            }
        };
    }
}
