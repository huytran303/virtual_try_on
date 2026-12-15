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
                    "Áo polo kẻ sọc ngang nhiều màu cổ bẻ, trẻ trung cho ngày hè.", PIQUE),
            new Garment("Phố cuối tuần", Category.MEN_OUTFIT, "men-1.jpg",
                    "Áo thun trắng cổ tròn phối quần jean xanh ống đứng và giày trắng.", null),
            new Garment("Suit xanh navy", Category.MEN_OUTFIT, "men-2.jpg",
                    "Vest và quần tây xanh đậm đi cùng sơ mi trắng mở cổ.", null),
            new Garment("Polo xanh rêu", Category.MEN_OUTFIT, "men-3.jpg",
                    "Áo polo xanh rêu phối quần kaki be và giày trắng.", null),
            new Garment("Hoodie đen", Category.MEN_OUTFIT, "men-4.jpg",
                    "Áo hoodie đen phối quần jogger xám bo gấu.", null),
            new Garment("Sơ mi xanh nhạt", Category.MEN_OUTFIT, "men-5.jpg",
                    "Sơ mi xanh xắn tay sơ vin với quần tây xanh đậm.", null),
            new Garment("Khoác nâu cát", Category.MEN_OUTFIT, "men-6.jpg",
                    "Sơ mi khoác ngoài áo thun trắng, phối quần đen ống đứng.", null),
            new Garment("Đỏ rượu vang", Category.MEN_OUTFIT, "men-7.jpg",
                    "Áo thun đỏ rượu phối quần short kaki màu cát.", null),
            new Garment("Denim xanh", Category.MEN_OUTFIT, "men-8.jpg",
                    "Áo khoác jean xanh ngoài áo trắng đi cùng quần dài màu kem.", null),
            new Garment("Xám công sở", Category.MEN_OUTFIT, "men-9.jpg",
                    "Áo len cổ tròn màu than phối quần tây xám sáng.", null),
            new Garment("Bộ be mùa hè", Category.MEN_OUTFIT, "men-10.jpg",
                    "Sơ mi ngắn tay mở cổ và quần short đồng màu be.", null),
            new Garment("Chân váy navy", Category.WOMEN_OUTFIT, "women-1.jpg",
                    "Sơ mi trắng tay dài phối chân váy xanh đậm xếp ly qua gối.", null),
            new Garment("Suit hồng phấn", Category.WOMEN_OUTFIT, "women-2.jpg",
                    "Blazer và quần tây hồng nhạt phối áo trắng cổ tròn.", null),
            new Garment("Đầm hoa đỏ", Category.WOMEN_OUTFIT, "women-3.jpg",
                    "Đầm đỏ hoa nhỏ, cổ chữ V, tay ngắn và chân váy xòe.", null),
            new Garment("Áo sọc đi phố", Category.WOMEN_OUTFIT, "women-4.jpg",
                    "Áo kẻ ngang trắng xanh phối quần jean xanh ống rộng.", null),
            new Garment("Bộ xanh lá nhạt", Category.WOMEN_OUTFIT, "women-5.jpg",
                    "Áo khoác dáng ngắn và quần dài màu xanh lá nhạt phối áo trắng.", null),
            new Garment("Đầm đen dài", Category.WOMEN_OUTFIT, "women-6.jpg",
                    "Đầm đen sát nách, chiết eo nhẹ, dài đến mắt cá chân.", null),
            new Garment("Sơ mi và short", Category.WOMEN_OUTFIT, "women-7.jpg",
                    "Sơ mi xanh nhạt xắn tay phối quần short be cạp cao.", null),
            new Garment("Cardigan kem", Category.WOMEN_OUTFIT, "women-8.jpg",
                    "Áo cardigan sáng màu cài cúc phối chân váy nâu xếp ly.", null),
            new Garment("Đầm tím nhạt", Category.WOMEN_OUTFIT, "women-9.jpg",
                    "Đầm tím pastel cổ vuông, tay phồng và chân váy xòe qua gối.", null),
            new Garment("Denim và quần đen", Category.WOMEN_OUTFIT, "women-10.jpg",
                    "Áo khoác jean xanh phối áo trắng và quần đen ống rộng.", null));

    @Bean
    CommandLineRunner seedGarments() {
        return args -> {
            // ponytail: ddl-auto=update never relaxes a constraint, and jobs with an uploaded garment have no
            // catalog garment. Move this to a Flyway migration when the project gets one.
            jdbc.execute("alter table try_on_jobs alter column garment_id drop not null");
            // PostgreSQL retains the original enum check when Hibernate adds new categories.
            if (Boolean.TRUE.equals(jdbc.execute((org.springframework.jdbc.core.ConnectionCallback<Boolean>)
                    c -> "PostgreSQL".equals(c.getMetaData().getDatabaseProductName())))) {
                jdbc.execute("""
                        do $$ begin
                          if exists (select 1 from pg_constraint where conrelid = 'garments'::regclass
                              and conname = 'garments_category_check'
                              and position('MEN_OUTFIT' in pg_get_constraintdef(oid)) = 0) then
                            alter table garments drop constraint garments_category_check,
                                add constraint garments_category_check check
                                (category in ('TSHIRT','SHIRT','POLO','MEN_OUTFIT','WOMEN_OUTFIT'));
                          end if;
                        end $$;
                        """);
            }
            var existing = garments.findAll().stream().map(g -> g.imageFile).toList();
            garments.saveAll(SEED.stream().filter(s -> !existing.contains(s.imageFile))
                    .map(s -> new Garment(s.name, s.category, s.imageFile, s.description, s.material)).toList());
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
