package vn.macon;

import java.util.List;
import org.springframework.boot.CommandLineRunner;
import org.springframework.context.annotation.Bean;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.*;
import vn.macon.Garment.Category;

@RestController
class GarmentController {
    private final GarmentRepo garments;
    private final JdbcTemplate jdbc;

    GarmentController(GarmentRepo garments, JdbcTemplate jdbc) {
        this.garments = garments;
        this.jdbc = jdbc;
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

    /** Sample catalog prepared by the team; images under static/garments, credits in README. */
    static final List<Garment> SEED = List.of(
            new Garment("Áo thun trắng basic", Category.TSHIRT, "tee-white.jpg",
                    "Áo thun trơn cổ tròn, form suông vừa người. Dễ phối với quần jean hoặc kaki.", COTTON),
            new Garment("Áo thun đen cổ tròn", Category.TSHIRT, "tee-black.jpg",
                    "Áo thun đen cổ tròn, form regular, hợp đi học và đi chơi hằng ngày.", COTTON),
            new Garment("Áo thun xanh navy", Category.TSHIRT, "tee-navy.jpg",
                    "Áo thun xanh navy cổ tròn, màu trầm dễ mặc, ít lộ vết bẩn.", COTTON),
            new Garment("Sơ mi trắng công sở", Category.SHIRT, "shirt-white.jpg",
                    "Sơ mi trắng tay dài cổ đức, form slim, phù hợp đi làm và phỏng vấn.", SHIRTING),
            new Garment("Sơ mi xanh dương", Category.SHIRT, "shirt-blue.jpg",
                    "Sơ mi xanh dương tay dài, màu nổi bật cho môi trường văn phòng.", SHIRTING),
            new Garment("Sơ mi kẻ ca rô nhạt", Category.SHIRT, "shirt-check.jpg",
                    "Sơ mi kẻ ca rô nhỏ tay dài, tạo điểm nhấn trẻ trung khi phối với quần tối màu.", SHIRTING),
            new Garment("Polo xanh bạc hà", Category.POLO, "polo-green.jpg",
                    "Áo polo xanh bạc hà cổ bẻ có nẹp cúc, lịch sự mà vẫn thoải mái.", PIQUE),
            new Garment("Polo xanh dương", Category.POLO, "polo-blue.jpg",
                    "Áo polo xanh dương cổ bẻ có túi ngực, màu nổi bật, hợp dịp gặp gỡ cuối tuần.", PIQUE),
            new Garment("Polo kẻ sọc ngang", Category.POLO, "polo-striped.jpg",
                    "Áo polo kẻ sọc ngang nhiều màu cổ bẻ, trẻ trung cho ngày hè.", PIQUE));

    @Bean
    CommandLineRunner seedGarments() {
        return args -> {
            // ponytail: ddl-auto=update never relaxes a constraint, and jobs with an uploaded garment have no
            // catalog garment. Move this to a Flyway migration when the project gets one.
            jdbc.execute("alter table try_on_jobs alter column garment_id drop not null");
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
