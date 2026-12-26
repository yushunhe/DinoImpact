using System.Collections.Generic;
using UnityEngine;

namespace DinoImpact
{
    /// <summary>
    /// Runtime pixel-art placeholder art. Drop a sprite with the same name into
    /// Assets/Resources/Dino/ and it replaces the generated version automatically.
    /// </summary>
    public static class DinoPixelArt
    {
        static readonly Dictionary<string, Sprite> Cache = new Dictionary<string, Sprite>();

        public static Sprite Get(string name)
        {
            if (string.IsNullOrEmpty(name)) name = "missing";
            if (Cache.TryGetValue(name, out Sprite cached)) return cached;

            Sprite loaded = Resources.Load<Sprite>("Dino/" + name);
            Sprite sprite = loaded != null ? Repivot(loaded, name) : Build(name);
            Cache[name] = sprite;
            return sprite;
        }

        /// <summary>
        /// Replacement art may be imported with any pivot. Re-wrap it with the
        /// pivot the game expects so dropped-in sprites line up correctly.
        /// </summary>
        static Sprite Repivot(Sprite raw, string name)
        {
            // The artist's overhead poses pivot under the body, ahead of the tail.
            if (name == "rider" || name.StartsWith("rider_") ||
                name.StartsWith("mount_comps_") || name.StartsWith("mount_trike_") ||
                name.StartsWith("mount_ankylo_") || name.StartsWith("mount_dein_") ||
                name.StartsWith("mount_pter_") || name.StartsWith("mount_para_") || name.StartsWith("mount_trex_") ||
                name == "enemy_trex" || name.StartsWith("enemy_trex_run") ||
                name.StartsWith("enemy_para_baby") || name.StartsWith("enemy_sauropod_walk")) return raw;
            Vector2 pivot = new Vector2(.5f, .5f);
            if (name.StartsWith("dino_") || name.StartsWith("mount_") ||
                name.StartsWith("enemy_"))
                pivot = new Vector2(.5f, .14f);
            else if (name == "rock" || name == "rock_small" || name == "log" ||
                     name == "pebble" ||
                     name == "grass_tuft" || name == "footprint" ||
                     name == "mushroom" || name == "spring" || name == "poop" || name == "poop_shadow")
                pivot = new Vector2(.5f, .3f);
            // 植被素材（Assets/Resources/Dino/*.png，来源 Assets/Art/gemini）：
            // 世界高度按这张表归一（PPU 反推），锚点在底边中心=触地点。
            else if (PlantUnits(name, out float units))
            {
                float ppu = raw.rect.height / units;
                var plant = Sprite.Create(raw.texture, raw.rect,
                    new Vector2(.5f, 0f), ppu, 0, SpriteMeshType.FullRect);
                plant.name = name;
                return plant;
            }
            if (raw.pivot == pivot && raw.border == Vector4.zero) return raw;
            var sprite = Sprite.Create(raw.texture, raw.rect, pivot, raw.pixelsPerUnit, 0, SpriteMeshType.FullRect);
            sprite.name = name;
            return sprite;
        }

        // World-space height each plant PNG gets normalized to (units).
        // The tree is ~2.5x the rider's dino so its frond structure reads
        // at the gameplay camera distance; the rest scale up proportionally.
        static bool PlantUnits(string name, out float units)
        {
            switch (name)
            {
                case "tree":            units = 6.5f; return true;   // tree
                case "grove":           units = 7.18f; return true;  // 小树林 composition
                case "grove_2":         units = 7.18f; return true;
                case "grove_3":         units = 7.18f; return true;
                case "grove_4":         units = 7.18f; return true;
                case "palm":            units = 3.2f; return true;
                case "bush":            units = 2.0f; return true;   // shrub
                case "cycad":           units = 2.4f; return true;
                case "fern":            units = 1.8f; return true;
                case "fern_frond":      units = 1.3f; return true;
                case "flower":          units = 1.2f; return true;   // clubmoss
                case "clubmoss_small":  units = 0.9f; return true;
                case "horsetail":       units = 1.8f; return true;
                case "horsetail_cone":  units = 1.4f; return true;
                case "crown":           units = 1.3f; return true;
                case "crown_small":     units = 0.9f; return true;
                default:                units = 0f;   return false;
            }
        }

        static Sprite Build(string name)
        {
            switch (name)
            {
                case "dino_idle": return Dino(0);
                case "dino_run0": return Dino(1);
                case "dino_run1": return Dino(2);
                case "shadow": return Shadow();
                case "egg": return Egg();
                case "rock": return Rock();
                case "rock_small": return Rock(true);
                case "log": return Log();
                case "bush": return Bush();
                case "tree": return Tree();
                case "fern": return Fern();
                case "flower": return Flower();
                case "pebble": return Pebble();
                case "ground_grass": return GroundGrass();
                case "ground_fern": return GroundFern();
                case "ground_swamp": return GroundSwamp();
                case "ground_path": return GroundPath();
                case "rider": return Rider();
                case "zzz": return Zzz();
                case "arrow": return ArrowArt();
                case "feather_hostile": return Feather();
                case "poop": return Poop();
                case "poop_shadow": return PoopShadow();
                case "grass_tuft": return GrassTuft();
                case "footprint": return Footprint();
                case "lightning": return Lightning();
                case "turn_pickup": return Mushroom(true);
                case "dizzy_stars": return DizzyStars();
                case "charge_impact": return ChargeImpact();
                case "mushroom": return Mushroom(false);
                case "spring": return Spring();
                case "fruit_energy": return EnergyFruit();
                case "fruit_life": return LifeFruit();
                case "rope_prompt": return Rope();
                case "mount_ring": return MountRing();
                case "Hud/stamina": return StaminaFrame();
                case "Hud/skill_glow": return SkillGlow();
                case "Hud/selection_field": return SelectionField();
            }
            if (name.StartsWith("Hud/emblem_")) return SkillEmblem(name);
            if (name.StartsWith("Hud/active_")) return SkillExpression(name);
            if (name.StartsWith("Hud/button")) return MenuButton(name);
            if (name.StartsWith("Hud/white_arrows_") || name.StartsWith("Hud/blue_arrows_"))
                return QuiverFeathers(name, name[name.Length - 1] - '0', name.StartsWith("Hud/blue_"));
            // Placeholder dinosaurs: same body, per-species palette + accessory.
            if (name.StartsWith("enemy_") || name.StartsWith("mount_"))
                return GenDino(name);
            if (name.StartsWith("rider_")) return Get("rider");
            return Missing();
        }

        // ------------------------------------------------------------- characters

        static Sprite Dino(int frame)
        {
            var c = new Canvas(32, 40);
            Color32 outline = Hex("#19351C");
            Color32 dark = Hex("#326A2B");
            Color32 body = Hex("#4F943A");
            Color32 light = Hex("#79C052");
            Color32 belly = Hex("#B7DF7C");
            Color32 plate = Hex("#F0CF6B");
            Color32 plateDark = Hex("#B78C35");
            Color32 eye = Hex("#F5FFE8");
            Color32 pupil = Hex("#12200F");
            Color32 claw = Hex("#EFE0A2");

            // tail (trails behind, toward the bottom of the screen)
            for (int i = 0; i < 11; i++)
            {
                float t = i / 10f;
                float tx = 14f - t * 12.5f;
                float ty = 11f - t * 8.5f;
                float r = 4.2f * (1f - t) + 1.1f;
                c.Ellipse(tx, ty, r, r, outline);
            }
            for (int i = 0; i < 11; i++)
            {
                float t = i / 10f;
                float tx = 14f - t * 12.5f;
                float ty = 11f - t * 8.5f;
                float r = 3.2f * (1f - t) + .6f;
                c.Ellipse(tx, ty, r, r, body);
            }
            c.Ellipse(5f, 4.5f, 2.2f, 2.2f, light);

            // legs: two frames alternate to fake a run cycle
            int leftLift = frame == 1 ? 2 : 0;
            int rightLift = frame == 2 ? 2 : 0;
            DrawLeg(c, 9, 2 + leftLift, outline, body, light, claw);
            DrawLeg(c, 20, 2 + rightLift, outline, body, light, claw);

            // body
            c.Ellipse(16f, 18f, 10.5f, 11.5f, outline);
            c.Ellipse(16f, 18f, 9.6f, 10.6f, dark);
            c.Ellipse(15.2f, 19f, 7.4f, 8.6f, body);
            c.Ellipse(12.8f, 21.5f, 3.6f, 5.2f, light);
            c.Ellipse(18.5f, 14f, 4.6f, 3.4f, belly);

            // little arms
            c.Ellipse(6.5f, 20f, 3.4f, 2.6f, outline);
            c.Ellipse(6.8f, 20f, 2.7f, 1.9f, body);
            c.Ellipse(25.5f, 20f, 3.4f, 2.6f, outline);
            c.Ellipse(25.2f, 20f, 2.7f, 1.9f, body);
            c.Rect(4, 18, 2, 2, claw);
            c.Rect(26, 18, 2, 2, claw);

            // dorsal plates down the spine
            DrawPlate(c, 16, 23.5f, 4.6f, plate, plateDark, outline);
            DrawPlate(c, 16, 18.5f, 4.0f, plate, plateDark, outline);
            DrawPlate(c, 15, 13.5f, 3.2f, plate, plateDark, outline);

            // neck + head
            c.Ellipse(16f, 27.5f, 5.2f, 6.2f, outline);
            c.Ellipse(16f, 28.2f, 4.4f, 5.3f, body);
            c.Ellipse(16f, 33f, 6.6f, 6.4f, outline);
            c.Ellipse(16f, 33.4f, 5.8f, 5.6f, body);
            c.Ellipse(13.5f, 35f, 2.8f, 2.2f, light);

            // eyes
            c.Ellipse(13.5f, 34.2f, 1.7f, 2.0f, eye);
            c.Ellipse(18.5f, 34.2f, 1.7f, 2.0f, eye);
            c.Ellipse(13.5f, 34.2f, .8f, 1.0f, pupil);
            c.Ellipse(18.5f, 34.2f, .8f, 1.0f, pupil);

            // snout + nostrils + teeth
            c.Ellipse(16f, 37.8f, 4.0f, 1.8f, outline);
            c.Ellipse(16f, 38f, 3.2f, 1.3f, dark);
            c.Rect(13, 37, 1, 1, outline);
            c.Rect(18, 37, 1, 1, outline);
            c.Rect(13, 36, 2, 1, claw);
            c.Rect(17, 36, 2, 1, claw);

            // head frill / tiny horns
            c.Triangle(10.5f, 37f, 7.5f, 39f, 9.5f, 34f, outline);
            c.Triangle(21.5f, 37f, 24.5f, 39f, 22.5f, 34f, outline);
            c.Triangle(10.8f, 37f, 8.5f, 38.4f, 10.2f, 35f, plate);
            c.Triangle(21.2f, 37f, 23.5f, 38.4f, 21.8f, 35f, plate);

            return c.ToSprite(nameof(Dino), 22f, new Vector2(.5f, .14f));
        }

        static void DrawLeg(Canvas c, int x, int y, Color32 outline, Color32 body, Color32 light, Color32 claw)
        {
            c.Rect(x - 1, y - 2, 7, 10, outline);
            c.Rect(x, y - 1, 5, 8, body);
            c.Rect(x, y + 4, 2, 3, light);
            c.Rect(x - 1, y - 3, 7, 2, outline);
            c.Rect(x - 1, y - 2, 3, 1, claw);
            c.Rect(x + 2, y - 2, 3, 1, claw);
        }

        static void DrawPlate(Canvas c, float x, float y, float r, Color32 plate, Color32 dark, Color32 outline)
        {
            c.Triangle(x, y + r, x - r * .8f, y, x + r * .8f, y, outline);
            c.Triangle(x, y - r * .8f, x - r * .8f, y, x + r * .8f, y, outline);
            c.Triangle(x, y + r - 1.2f, x - r * .55f, y, x + r * .55f, y, plate);
            c.Triangle(x, y - r + 1.2f, x - r * .55f, y, x + r * .55f, y, dark);
        }

        // ---------------------------------------------------------------- pickups

        static Sprite Egg()
        {
            var c = new Canvas(16, 20);
            Color32 outline = Hex("#4C3A18");
            Color32 shell = Hex("#FFE9B0");
            Color32 shade = Hex("#E3C47C");
            Color32 spot = Hex("#8E6B2D");
            Color32 shine = Hex("#FFFBE0");
            c.Ellipse(8f, 10f, 6.6f, 8.4f, outline);
            c.Ellipse(8f, 10f, 5.8f, 7.6f, shell);
            c.Ellipse(9.4f, 8.5f, 4.2f, 5.5f, shade);
            c.Ellipse(8f, 11f, 4.8f, 6.4f, shell);
            c.Ellipse(6.2f, 13.2f, 1.5f, 2.3f, shine);
            c.Ellipse(9.5f, 12.5f, 1.0f, 1.3f, spot);
            c.Ellipse(5.6f, 8.2f, .9f, 1.2f, spot);
            c.Ellipse(10.4f, 6.5f, .8f, 1.0f, spot);
            return c.ToSprite(nameof(Egg), 16f, new Vector2(.5f, .5f));
        }

        // -------------------------------------------------------------- obstacles

        // Rows run from the crown to the ground. Digits select a palette swatch
        // and dots leave the canvas clear. Keep the original canvas and pivot so
        // both log orientations still turn about the same point.
        static void PaintRows(Canvas canvas, Color32[] palette, params string[] rows)
        {
            for (int row = 0; row < rows.Length; row++)
            {
                string pixels = rows[row];
                for (int x = 0; x < pixels.Length; x++)
                {
                    if (pixels[x] != '.')
                        canvas.Set(x, canvas.H - 1 - row, palette[pixels[x] - '0']);
                }
            }
        }

        static Sprite Rock(bool small = false)
        {
            var c = new Canvas(small ? 18 : 24, small ? 15 : 20);
            // Forest shade, slate faces, warm sunlit edges, then two lichen tones.
            var stone = new[] {
                Hex("#414643"), Hex("#515956"), Hex("#626c69"), Hex("#79827a"),
                Hex("#92998b"), Hex("#adaf98"), Hex("#687649"), Hex("#889558")
            };
            if (small)
            {
                // A low, chipped slab with a long light-catching lip.
                PaintRows(c, stone,
                    ".", ".", ".",
                    "........44443",
                    "......445544433",
                    "....444443333332",
                    "...44333333222221",
                    "..333322224432221",
                    ".2344444333222111",
                    ".3222222222111110",
                    "..21111111111000",
                    "...11000000000");
            }
            else
            {
                // Broad upper shelf and a shaded shoulder split by a seam.
                PaintRows(c, stone,
                    ".", ".",
                    ".........444433",
                    ".......445554443",
                    "......44444443333",
                    ".....44443333333443",
                    "....7443332222244333",
                    "...774333222224332222",
                    "...663332222233222221",
                    "..63333222222322222211",
                    "..33333222221132222111",
                    ".233334444311122211111",
                    ".234443333322211111110",
                    ".223333322222211111110",
                    "..2222222222111111100",
                    "...22111111111110000",
                    ".....1111100000000",
                    "........00000");
            }
            // A split across the lit face, moss and flecks at the foot.
            if (!small)
            {
                c.Line(11, 16, 9, 13, 1, stone[2]);
                c.Line(9, 13, 12, 11, 1, stone[1]);
                c.Line(12, 11, 11, 9, 1, stone[1]);
                c.Rect(16, 5, 4, 2, stone[6]);
                c.Rect(17, 7, 3, 1, stone[7]);
            }
            c.Line(4, 6, 7, 7, 1, stone[5]);
            c.Rect(5, 4, 2, 1, stone[6]);
            return c.ToSprite(small ? "rock_small" : "rock", 15f, new Vector2(.5f, .5f));
        }

        static Sprite Log()
        {
            var c = new Canvas(32, 16);
            // First five swatches are the live tree fern's bark ramp. The pale
            // fibres appear only at the break; moss follows a single damp ridge.
            var bark = new[] {
                Hex("#4c3426"), Hex("#66452e"), Hex("#805336"), Hex("#975e3b"),
                Hex("#ac744a"), Hex("#c69561"), Hex("#d5ae78"), Hex("#33582e"),
                Hex("#5b8540"), Hex("#88a452")
            };
            PaintRows(c, bark,
                "......32",
                ".......32............32",
                "..43....32..........321...43",
                "...342..432.....98843223343453",
                "....344223433398887333444445653",
                ".3322343334988873333223322456552",
                "...12343338773333222122332456352",
                ".....223332333222433333222455452",
                "...33223322221443332221122453531",
                ".332212332344333222111222243531",
                "....122212222222112222211123321",
                "...2211.1221111122221111101221",
                "..321....1112222111110000011",
                ".21.......01111100000",
                "...........00000");
            c.Ellipse(27, 8, 4, 5, bark[0]);
            c.Ellipse(27, 8, 3, 4, bark[6]);
            c.Ellipse(27, 8, 2, 3, bark[3]);
            c.Ellipse(27, 8, 1, 2, bark[5]);
            c.Line(8, 10, 16, 12, 2, bark[7]);
            c.Line(9, 11, 16, 13, 1, bark[9]);
            return c.ToSprite("log", 16f, new Vector2(.5f, .5f));
        }

        static Sprite Bush()
        {
            var c = new Canvas(24, 20);
            Color32 outline = Hex("#1C3B1C");
            Color32 dark = Hex("#2F6428");
            Color32 mid = Hex("#4A8A38");
            Color32 light = Hex("#6FB052");
            Color32 berry = Hex("#D9584A");
            c.Ellipse(12f, 8f, 11f, 7f, outline);
            c.Ellipse(7f, 10f, 6f, 6f, outline);
            c.Ellipse(17f, 11f, 6.5f, 6f, outline);
            c.Ellipse(12f, 5f, 7f, 4f, dark);
            c.Ellipse(11f, 9f, 9f, 5.5f, mid);
            c.Ellipse(7f, 11f, 4.6f, 4.4f, light);
            c.Ellipse(16.5f, 12f, 4.2f, 4f, mid);
            c.Ellipse(5f, 8f, 1.4f, 1.4f, berry);
            c.Ellipse(18f, 7f, 1.3f, 1.3f, berry);
            c.Ellipse(12f, 13f, 1.2f, 1.2f, berry);
            return c.ToSprite("bush", 18f, new Vector2(.5f, .3f));
        }

        static Sprite Tree()
        {
            var c = new Canvas(48, 48);
            Color32 outline = Hex("#173318");
            Color32 dark = Hex("#2C5A27");
            Color32 mid = Hex("#477F32");
            Color32 light = Hex("#6DA84A");
            Color32 trim = Hex("#8CC762");
            Color32 trunk = Hex("#5B3B1E");

            // trunk peeking out under the canopy
            c.Rect(21, 3, 7, 14, outline);
            c.Rect(22, 3, 5, 13, trunk);

            // canopy: outlined blob, then lighter layers
            c.Ellipse(24f, 28f, 23f, 20f, outline);
            c.Ellipse(24f, 28f, 21f, 18f, dark);
            c.Ellipse(17f, 31f, 12f, 12f, mid);
            c.Ellipse(31f, 32f, 12f, 12f, mid);
            c.Ellipse(24f, 22f, 14f, 9f, mid);
            c.Ellipse(15f, 32f, 7f, 7f, light);
            c.Ellipse(28f, 35f, 8f, 7f, light);
            c.Ellipse(35f, 29f, 5f, 5f, trim);
            c.Ellipse(13f, 25f, 4f, 4f, trim);
            c.Ellipse(24f, 16f, 5f, 4f, dark);
            return c.ToSprite("tree", 24f, new Vector2(.5f, .3f));
        }

        static Sprite Fern()
        {
            var c = new Canvas(24, 20);
            Color32 outline = Hex("#1D3E1E");
            Color32 dark = Hex("#2F652A");
            Color32 mid = Hex("#4E8C39");
            Color32 light = Hex("#76B352");
            c.Line(12, 1, 12, 12, 2, outline);
            c.Line(12, 2, 12, 12, 1, mid);
            for (int i = 0; i < 4; i++)
            {
                int y = 4 + i * 3;
                c.Line(12, y, 3 - i, y + 6 - i, 1, outline);
                c.Line(12, y, 21 + i, y + 6 - i, 1, outline);
                c.Line(12, y, 4 - i, y + 5 - i, 1, i % 2 == 0 ? mid : dark);
                c.Line(12, y, 20 + i, y + 5 - i, 1, i % 2 == 0 ? mid : dark);
            }
            c.Ellipse(12f, 13f, 2.2f, 2.4f, light);
            c.Ellipse(4f, 12f, 1.5f, 1.5f, light);
            c.Ellipse(20f, 12f, 1.5f, 1.5f, light);
            return c.ToSprite("fern", 18f, new Vector2(.5f, .15f));
        }

        static Sprite Flower()
        {
            var c = new Canvas(10, 10);
            Color32 outline = Hex("#3E2E14");
            Color32 petal = Hex("#F2D05B");
            Color32 heart = Hex("#D96A3C");
            c.Ellipse(5f, 5f, 3f, 3f, outline);
            c.Ellipse(5f, 7f, 2f, 2f, petal);
            c.Ellipse(5f, 3f, 2f, 2f, petal);
            c.Ellipse(3f, 5f, 2f, 2f, petal);
            c.Ellipse(7f, 5f, 2f, 2f, petal);
            c.Ellipse(5f, 5f, 1.2f, 1.2f, heart);
            return c.ToSprite("flower", 12f, new Vector2(.5f, .3f));
        }

        static Sprite Pebble()
        {
            var c = new Canvas(10, 8);
            Color32 outline = Hex("#4A4537");
            Color32 mid = Hex("#827B68");
            Color32 light = Hex("#B1A78F");
            c.Ellipse(5f, 3.5f, 4f, 3f, outline);
            c.Ellipse(5f, 4f, 3.2f, 2.4f, mid);
            c.Ellipse(4f, 5f, 1.4f, 1f, light);
            return c.ToSprite("pebble", 16f, new Vector2(.5f, .4f));
        }

        static Sprite Shadow()
        {
            var c = new Canvas(28, 14);
            Color32 inner = new Color32(12, 28, 12, 105);
            Color32 outer = new Color32(12, 28, 12, 42);
            c.Ellipse(14f, 7f, 13f, 6.2f, outer);
            c.Ellipse(14f, 7f, 11f, 4.8f, inner);
            return c.ToSprite("shadow", 18f, new Vector2(.5f, .5f));
        }

        // ------------------------------------------- design-doc entities (placeholders)
        //
        // Every dinosaur in 1.2.6/1.2.7 reuses one base body with a species
        // palette + one silhouette accessory. This is deliberately rough: real
        // pixel art drops in later as Assets/Resources/Dino/<name>.png.

        enum Feature { None, Horns, Crest, Plates, BigJaw, Feathers, Wings }

        struct Palette
        {
            public Color32 outline, dark, body, light, belly, plate, plateDark;
        }

        static Palette Pal(string outline, string dark, string body, string light, string belly, string plate)
        {
            return new Palette
            {
                outline = Hex(outline), dark = Hex(dark), body = Hex(body),
                light = Hex(light), belly = Hex(belly), plate = Hex(plate),
                plateDark = Hex("#00000055"),
            };
        }

        /// <summary>Parses mount_&lt;sp&gt;_run0/run1/sleep and enemy_&lt;sp&gt; names.</summary>
        static Sprite GenDino(string name)
        {
            bool isMount = name.StartsWith("mount_");
            string rest = name.Substring(isMount ? 6 : 6);
            string sp = rest;
            int frame = 0;
            bool sleeping = false;
            float ppu = 22f;
            Feature feat = Feature.None;

            if (rest.EndsWith("_run0")) { sp = rest.Substring(0, rest.Length - 5); frame = 1; }
            else if (rest.EndsWith("_run1")) { sp = rest.Substring(0, rest.Length - 5); frame = 2; }
            else if (isMount && rest.EndsWith("_sleep"))
            {
                sp = rest.Substring(0, rest.Length - 6);
                sleeping = true;
            }

            Palette p;
            switch (sp)
            {
                case "comps": p = Pal("#3A2F1E", "#8A6A42", "#B08B58", "#D2AC77", "#EAD4A8", "#6B4F2C"); ppu = 30; feat = Feature.None; break;
                case "trike": p = Pal("#2A2013", "#7A5533", "#9C6F42", "#C08F55", "#E4C48C", "#EAD4A8"); ppu = 18; feat = Feature.Horns; break;
                case "ankylo": p = Pal("#1C2A14", "#4F6134", "#6B7F45", "#8FA35E", "#C8CE96", "#E9E2A8"); ppu = 17; feat = Feature.Plates; break;
                case "trex": p = Pal("#2B1410", "#7E3325", "#A54A35", "#C86B4E", "#E9A97F", "#5A2418"); ppu = isMount ? 20 : 14; feat = Feature.BigJaw; break;
                case "dein": p = Pal("#14281F", "#2F6B52", "#3F8F6B", "#63B78C", "#A8DCC0", "#F2C14E"); ppu = 24; feat = Feature.Feathers; break;
                case "para": p = Pal("#241A28", "#5E4A66", "#7E6688", "#A286AC", "#D8C0DD", "#F2C14E"); ppu = 18; feat = Feature.Crest; break;
                case "pter": p = Pal("#20140A", "#66503A", "#8A6E50", "#B49A72", "#E2CFAE", "#3A2A1A"); ppu = 22; feat = Feature.Wings; break;
                case "para_baby": p = Pal("#243A1E", "#5C8A3F", "#79B052", "#A5D279", "#E0F2B8", "#5C8A3F"); ppu = 40; break;
                default: p = Pal("#19351C", "#326A2B", "#4F943A", "#79C052", "#B7DF7C", "#F0CF6B"); break;
            }
            if (sp == "comps" || sp == "dein") ppu = isMount ? ppu : ppu * .9f;
            if (sp == "sauropod") return Sauropod();
            if (sp == "pter" && !isMount) return PteroSilhouette();

            return DinoBody(frame, p, feat, sleeping, ppu, name);
        }

        /// <summary>The base runner body, recoloured per species.</summary>
        static Sprite DinoBody(int frame, Palette p, Feature feat, bool sleeping, float ppu, string name)
        {
            var c = new Canvas(32, 40);
            Color32 eye = Hex("#F5FFE8"), pupil = Hex("#12200F"), claw = Hex("#EFE0A2");

            for (int i = 0; i < 11; i++)
            {
                float t = i / 10f;
                float tx = 14f - t * 12.5f, ty = 11f - t * 8.5f, r = 4.2f * (1f - t) + 1.1f;
                c.Ellipse(tx, ty, r, r, p.outline);
            }
            for (int i = 0; i < 11; i++)
            {
                float t = i / 10f;
                float tx = 14f - t * 12.5f, ty = 11f - t * 8.5f, r = 3.2f * (1f - t) + .6f;
                c.Ellipse(tx, ty, r, r, p.body);
            }

            int leftLift = frame == 1 ? 2 : 0, rightLift = frame == 2 ? 2 : 0;
            DrawLeg(c, 9, 2 + leftLift, p.outline, p.body, p.light, claw);
            DrawLeg(c, 20, 2 + rightLift, p.outline, p.body, p.light, claw);

            if (feat == Feature.Wings)
            {
                c.Triangle(16, 24, -2, 30, 6, 12, p.outline);
                c.Triangle(16, 24, 34, 30, 26, 12, p.outline);
                c.Triangle(16, 23.5f, 0, 28.5f, 6, 13, p.dark);
                c.Triangle(16, 23.5f, 32, 28.5f, 26, 13, p.dark);
            }

            c.Ellipse(16f, 18f, 10.5f, 11.5f, p.outline);
            c.Ellipse(16f, 18f, 9.6f, 10.6f, p.dark);
            c.Ellipse(15.2f, 19f, 7.4f, 8.6f, p.body);
            c.Ellipse(12.8f, 21.5f, 3.6f, 5.2f, p.light);
            c.Ellipse(18.5f, 14f, 4.6f, 3.4f, p.belly);

            c.Ellipse(6.5f, 20f, 3.4f, 2.6f, p.outline);
            c.Ellipse(6.8f, 20f, 2.7f, 1.9f, p.body);
            c.Ellipse(25.5f, 20f, 3.4f, 2.6f, p.outline);
            c.Ellipse(25.2f, 20f, 2.7f, 1.9f, p.body);

            DrawPlate(c, 16, 23.5f, 4.6f, p.plate, p.plateDark, p.outline);
            DrawPlate(c, 16, 18.5f, 4.0f, p.plate, p.plateDark, p.outline);
            if (feat == Feature.Plates)
            {
                DrawPlate(c, 9, 21, 2.6f, p.plate, p.plateDark, p.outline);
                DrawPlate(c, 23, 21, 2.6f, p.plate, p.plateDark, p.outline);
                DrawPlate(c, 8, 15, 2.2f, p.plate, p.plateDark, p.outline);
                DrawPlate(c, 24, 15, 2.2f, p.plate, p.plateDark, p.outline);
            }

            c.Ellipse(16f, 27.5f, 5.2f, 6.2f, p.outline);
            c.Ellipse(16f, 28.2f, 4.4f, 5.3f, p.body);
            float headR = feat == Feature.BigJaw ? 7.2f : 6.6f;
            c.Ellipse(16f, 33f, headR, 6.4f, p.outline);
            c.Ellipse(16f, 33.4f, headR - .8f, 5.6f, p.body);
            c.Ellipse(13.5f, 35f, 2.8f, 2.2f, p.light);

            if (sleeping)
            {
                c.Line(12, 34, 15, 34, 1, pupil);
                c.Line(17, 34, 20, 34, 1, pupil);
            }
            else
            {
                c.Ellipse(13.5f, 34.2f, 1.7f, 2.0f, eye);
                c.Ellipse(18.5f, 34.2f, 1.7f, 2.0f, eye);
                c.Ellipse(13.5f, 34.2f, .8f, 1.0f, pupil);
                c.Ellipse(18.5f, 34.2f, .8f, 1.0f, pupil);
            }

            c.Ellipse(16f, 37.8f, feat == Feature.BigJaw ? 4.6f : 4.0f, 1.8f, p.outline);
            c.Ellipse(16f, 38f, feat == Feature.BigJaw ? 3.8f : 3.2f, 1.3f, p.dark);
            if (feat == Feature.BigJaw)
            {
                c.Triangle(13, 37, 14.5f, 35, 12, 35, claw);
                c.Triangle(19, 37, 17.5f, 35, 20, 35, claw);
            }
            else
            {
                c.Rect(13, 36, 2, 1, claw);
                c.Rect(17, 36, 2, 1, claw);
            }

            if (feat == Feature.Horns)
            {
                c.Triangle(16, 40, 15, 36, 17, 36, Hex("#EFE0A2"));
                c.Triangle(11, 38, 12, 35, 13.5f, 36.5f, Hex("#EFE0A2"));
                c.Triangle(21, 38, 20, 35, 18.5f, 36.5f, Hex("#EFE0A2"));
            }
            if (feat == Feature.Crest)
            {
                c.Triangle(16, 41, 12, 35, 20, 35, p.plate);
                c.Triangle(16, 40, 13, 35.5f, 19, 35.5f, p.dark);
            }
            if (feat == Feature.Feathers)
            {
                c.Triangle(6, 24, 3, 28, 8, 27, p.light);
                c.Triangle(26, 24, 29, 28, 24, 27, p.light);
                c.Triangle(4, 6, 1, 10, 7, 9, p.light);
                c.Triangle(28, 6, 31, 10, 25, 9, p.light);
            }

            return c.ToSprite(name, ppu, new Vector2(.5f, .14f));
        }

        /// <summary>Huge striding legs only — the player sees the lower half.</summary>
        static Sprite Sauropod()
        {
            var c = new Canvas(64, 96);
            Color32 outline = Hex("#241A10"), pillar = Hex("#6E5A40"), lit = Hex("#93795A"), toe = Hex("#E0D2AE");
            for (int i = 0; i < 2; i++)
            {
                int x = 18 + i * 28;
                c.Rect(x - 8, 2, 16, 86, outline);
                c.Rect(x - 6, 4, 12, 82, pillar);
                c.Rect(x - 6, 4, 4, 82, lit);
                c.Ellipse(x, 4f, 8f, 4f, outline);
                c.Rect(x - 5, 1, 3, 2, toe);
                c.Rect(x + 2, 1, 3, 2, toe);
            }
            c.Ellipse(32f, 90f, 26f, 12f, outline);
            c.Ellipse(32f, 91f, 23f, 9f, pillar);
            return c.ToSprite("enemy_sauropod", 26f, new Vector2(.5f, .1f));
        }

        /// <summary>Dark gliding silhouette for the pteranodon fly-over.</summary>
        static Sprite PteroSilhouette()
        {
            var c = new Canvas(48, 24);
            Color32 dark = new Color32(24, 20, 14, 220);
            Color32 edge = Hex("#0C0A06");
            c.Triangle(24, 16, 2, 22, 10, 4, edge);
            c.Triangle(24, 16, 46, 22, 38, 4, edge);
            c.Triangle(24, 15, 5, 21, 11, 6, dark);
            c.Triangle(24, 15, 43, 21, 37, 6, dark);
            c.Ellipse(24f, 12f, 6f, 4f, edge);
            c.Ellipse(24f, 12f, 5f, 3f, dark);
            c.Triangle(30, 13, 38, 15, 30, 10, edge);
            return c.ToSprite("enemy_ptero", 20f, new Vector2(.5f, .5f));
        }

        static Sprite Rider()
        {
            var c = new Canvas(16, 20);
            Color32 outline = Hex("#2A1C10"), skin = Hex("#C89A6B"), tunic = Hex("#7A4A2A"),
                      hair = Hex("#3A2412"), strap = Hex("#4E3320");
            c.Ellipse(8f, 14f, 4.6f, 4.6f, outline);      // head
            c.Ellipse(8f, 14f, 3.8f, 3.8f, skin);
            c.Ellipse(8f, 16.4f, 4.0f, 2.6f, hair);       // hair cap
            c.Rect(5, 12, 1, 1, outline); c.Rect(10, 12, 1, 1, outline); // eyes
            c.Ellipse(8f, 6.5f, 4.6f, 6.0f, outline);     // torso
            c.Ellipse(8f, 6.5f, 3.8f, 5.2f, tunic);
            c.Rect(6, 9, 4, 2, strap);
            c.Ellipse(4f, 8f, 1.6f, 3f, outline); c.Ellipse(4f, 8f, 1.1f, 2.5f, skin);
            c.Ellipse(12f, 8f, 1.6f, 3f, outline); c.Ellipse(12f, 8f, 1.1f, 2.5f, skin);
            c.Rect(5, 0, 2, 5, outline); c.Rect(9, 0, 2, 5, outline);  // legs
            return c.ToSprite("rider", 30f, new Vector2(.5f, .1f));
        }

        static Sprite Zzz()
        {
            var c = new Canvas(38, 28);
            void Z(int x, int y, int size)
            {
                for (int width = 5; width >= 3; width -= 2)
                {
                    Color32 ink = Hex(width == 5 ? "#18334E" : "#ECFEFF");
                    c.Line(x, y + size, x + size, y + size, width, ink);
                    c.Line(x + size, y + size, x, y, width, ink);
                    c.Line(x, y, x + size, y, width, ink);
                }
                c.Line(x, y - 1, x + size, y - 1, 1, Hex("#74D5ED"));
            }
            Z(2, 3, 6);
            Z(13, 8, 7);
            Z(25, 14, 10);
            return c.ToSprite("zzz", 22f, new Vector2(.5f, .5f));
        }

        // Each number face has one atlas. Narrow glyphs have their
        // own advances so "1,234 m" stays centred without stretching the art.
        static Dictionary<char, Sprite> _statGlyphs, _badgeGlyphs;

        public static Dictionary<char, Sprite> NumberGlyphs(bool badge)
        {
            var cached = badge ? _badgeGlyphs : _statGlyphs;
            if (cached != null) return cached;
            // Each byte is a row of pixels, from the crown down to the baseline.
            var rows = badge ? new Dictionary<char, byte[]>
            {
                ['0'] = new byte[] { 30, 51, 51, 51, 51, 51, 51, 30 },
                ['1'] = new byte[] { 12, 28, 60, 12, 12, 12, 12, 63 },
                ['2'] = new byte[] { 30, 51, 3, 7, 14, 28, 56, 63 },
                ['3'] = new byte[] { 62, 3, 3, 30, 3, 3, 51, 30 },
                ['4'] = new byte[] { 6, 14, 30, 54, 54, 63, 6, 6 },
                ['5'] = new byte[] { 63, 48, 48, 62, 3, 3, 51, 30 },
                ['6'] = new byte[] { 30, 48, 48, 62, 51, 51, 51, 30 },
                ['7'] = new byte[] { 63, 51, 3, 6, 12, 12, 24, 24 },
                ['8'] = new byte[] { 30, 51, 51, 30, 51, 51, 51, 30 },
                ['9'] = new byte[] { 30, 51, 51, 51, 31, 3, 3, 30 },
            } : new Dictionary<char, byte[]>
            {
                ['0'] = new byte[] { 14, 27, 27, 27, 27, 27, 14 },
                ['1'] = new byte[] { 6, 14, 6, 6, 6, 6, 15 },
                ['2'] = new byte[] { 14, 27, 3, 6, 12, 24, 31 },
                ['3'] = new byte[] { 30, 3, 3, 14, 3, 27, 14 },
                ['4'] = new byte[] { 6, 14, 22, 22, 31, 6, 6 },
                ['5'] = new byte[] { 31, 24, 24, 30, 3, 27, 14 },
                ['6'] = new byte[] { 14, 24, 24, 30, 27, 27, 14 },
                ['7'] = new byte[] { 31, 3, 6, 6, 12, 12, 12 },
                ['8'] = new byte[] { 14, 27, 27, 14, 27, 27, 14 },
                ['9'] = new byte[] { 14, 27, 27, 15, 3, 3, 14 },
                ['m'] = new byte[] { 0, 0, 54, 107, 107, 107, 107 },
                ['s'] = new byte[] { 0, 0, 15, 24, 14, 3, 30 },
                [','] = new byte[] { 0, 0, 0, 0, 0, 3, 3, 2 },
                ['+'] = new byte[] { 0, 4, 4, 31, 4, 4, 0 },
                [' '] = new byte[0],
            };
            var c = new Canvas(128, badge ? 11 : 10);
            var rects = new Dictionary<char, Rect>();
            var shade = Hex(badge ? "#AC4C18" : "#674126");
            var rim = Hex("#17141C");
            var light = Hex(badge ? "#FFFAD6" : "#FFFFFF");
            var face = Hex(badge ? "#FFCE4E" : "#FFF2CE");
            var foot = Hex(badge ? "#FE8B25" : "#EDC17D");
            int pen = 0;
            foreach (var pair in rows)
            {
                char ch = pair.Key;
                int bits = badge ? 6 : ch == 'm' ? 7 : ch == '1' ? 4 : ch == ',' ? 2 : 5;
                int width = ch == ' ' ? 2 : bits + (badge ? 4 : 2);
                rects[ch] = new Rect(pen, 0, width, c.H);
                for (int pass = 0; pass < 3; pass++)
                for (int row = 0; row < pair.Value.Length; row++)
                for (int col = 0; col < bits; col++)
                {
                    if ((pair.Value[row] & (1 << (bits - col - 1))) == 0) continue;
                    int x = pen + 1 + col + (badge ? (7 - row) / 3 : 0);
                    int y = c.H - 2 - row;
                    if (pass == 0) c.Rect(x - 1, y - 2, 3, 4, rim);
                    else if (pass == 1) c.Set(x, y - 1, shade);
                    else c.Set(x, y, row < 2 ? light : row < 5 ? face : foot);
                }
                pen += width;
            }
            var atlas = c.ToTexture(badge ? "badge_digits" : "stat_digits");
            var glyphs = new Dictionary<char, Sprite>();
            foreach (var pair in rects)
                glyphs[pair.Key] = Sprite.Create(atlas, pair.Value, new Vector2(.5f, .5f),
                    100f, 0, SpriteMeshType.FullRect);
            if (badge) _badgeGlyphs = glyphs;
            else _statGlyphs = glyphs;
            return glyphs;
        }

        // A tintable carved face with a separate enamel inlay. The selection
        // tint can change without recolouring the brass edge or action symbol.
        static Sprite MenuButton(string name)
        {
            var c = new Canvas(128, 22);
            bool baseLayer = name == "Hud/button";
            var dark = Hex("#17181B");
            var bronze = Hex("#995629");
            var gold = Hex("#EFA944");
            var light = Hex("#FFF3BA");
            for (int y = 0; y < c.H; y++)
            {
                int inset = Mathf.Max(0, 5 - Mathf.Min(y, c.H - 1 - y));
                for (int x = inset; x < c.W - inset; x++)
                {
                    int edge = Mathf.Min(Mathf.Min(x - inset, c.W - 1 - x - inset), Mathf.Min(y, c.H - 1 - y));
                    if (baseLayer)
                    {
                        byte v = (byte)(y <= 4 ? 182 : y >= 17 ? 255 : 234);
                        if ((x + 2 * y) % 23 < 3 && (y == 5 || y == 16)) v -= 22;
                        c.Set(x, y, new Color32(v, v, v, 255));
                    }
                    else if (edge == 0) c.Set(x, y, dark);
                    else if (edge == 1) c.Set(x, y, y > 11 ? gold : bronze);
                    else if (edge == 2 && y < 4) c.Set(x, y, new Color32(50, 22, 10, 150));
                }
            }
            if (name == "Hud/button_roster")
            {
                c.Rect(33, 5, 1, 12, bronze);
                c.Rect(34, 6, 1, 10, gold);
            }
            else if (!baseLayer)
            {
                // Gem at the right and a dark, stepped socket for the action icon.
                for (int i = -4; i <= 4; i++)
                {
                    int span = 4 - Mathf.Abs(i);
                    c.Rect(117 - span, 11 + i, 1 + span * 2, 1, dark);
                    if (span >= 2) c.Rect(119 - span, 11 + i, span * 2 - 3, 1, i > 0 ? light : gold);
                }
                c.Rect(5, 5, 18, 12, dark);
                c.Rect(7, 3, 14, 16, dark);
                c.Rect(23, 5, 1, 12, bronze);
                c.Rect(24, 6, 1, 10, gold);
                var mint = Hex("#85E5B3");
                switch (name)
                {
                    case "Hud/button_start":
                        c.Ellipse(14, 9, 4, 3, gold);
                        c.Triangle(11, 10, 7, 16, 13, 12, gold);
                        c.Triangle(13, 10, 14, 18, 16, 11, light);
                        c.Triangle(16, 10, 21, 16, 15, 12, gold);
                        c.Rect(12, 9, 3, 1, light);
                        break;
                    case "Hud/button_resume":
                        c.Triangle(10, 5, 10, 17, 20, 11, mint);
                        c.Line(10, 16, 17, 12, 1, light);
                        break;
                    case "Hud/button_retry":
                        c.Ellipse(14, 11, 6, 6, gold);
                        c.Ellipse(14, 11, 3.5f, 3.5f, dark);
                        c.Rect(7, 9, 5, 5, dark);
                        c.Triangle(7, 16, 8, 10, 14, 12, light);
                        c.Rect(16, 14, 2, 1, light);
                        break;
                    case "Hud/button_home":
                        c.Rect(9, 6, 10, 6, light);
                        c.Triangle(6, 11, 14, 18, 22, 11, gold);
                        c.Rect(13, 6, 3, 4, bronze);
                        c.Line(8, 13, 14, 17, 1, light);
                        break;
                    case "Hud/button_window":
                        c.Rect(8, 7, 13, 9, mint);
                        c.Rect(10, 9, 9, 5, dark);
                        c.Rect(8, 15, 13, 1, light);
                        c.Rect(13, 5, 3, 2, light);
                        c.Rect(10, 4, 9, 1, gold);
                        break;
                }
            }
            return c.ToSprite(name, 100f, new Vector2(.5f, .5f));
        }

        // Overhead jungle clearing. All coordinates use the same four-pixel grid
        // as the selection layout, so the stride stays inside the inlaid track.
        static Sprite SelectionField()
        {
            var c = new Canvas(480, 270);
            var rng = new System.Random(731);
            Color32 night = Hex("#081B21"), jade = Hex("#20544C"), moss = Hex("#78B373");
            Color32 dark = Hex("#0B2527"), bronze = Hex("#99612E"), gold = Hex("#E6AD50");
            Color32 sun = Hex("#FFED9C"), aqua = Hex("#89F2CD"), patina = Hex("#41735B");
            const int cx = 222, cy = 136;
            for (int y = 0; y < c.H; y++)
            for (int x = 0; x < c.W; x++)
            {
                int dx = x - cx, dy = y - cy;
                float r = Mathf.Sqrt(dx * dx + dy * dy);
                float patch = Mathf.PerlinNoise(x * .055f, y * .055f) - .5f;
                float ray = Mathf.Max(0, Mathf.Sin((x - y * .54f) * .15f)) * .06f;
                float light = 1 - r / 136 + patch * .23f + ray + rng.Next(-2, 3) * .01f;
                var color = light < .46f ? Color32.Lerp(night, jade, light * 2.17f)
                    : Color32.Lerp(jade, moss, (light - .46f) * 1.65f);
                if (r > 79 && r < 91) color = dark;
                if (r > 81 && r < 89)
                {
                    float block = Mathf.Atan2(dy, dx) * 16 / Mathf.PI + 16;
                    if (block % 1 > .07f)
                        color = Color32.Lerp(jade, patina, r < 87 ? .35f + .15f * ((int)block % 3) : 1);
                }
                if (Mathf.Abs(r - 80) < .62f) color = aqua;
                if (Mathf.Abs(r - 90) < .65f) color = gold;
                if (Mathf.Abs(r - 75) < .52f && Mathf.Abs(dx * dy) > 800) color = patina;
                c.Set(x, y, color);
            }

            // Two-tone fern fronds overlap the outer edge of the clearing.
            for (int i = 0; i < 96; i++)
            {
                float angle = (float)rng.NextDouble() * 2 * Mathf.PI;
                float vx = Mathf.Cos(angle), vy = Mathf.Sin(angle);
                int radius = rng.Next(94, 130);
                int x = cx + Mathf.RoundToInt(vx * radius), y = cy + Mathf.RoundToInt(vy * radius);
                int len = Mathf.Min(rng.Next(12, 36), 132 - radius);
                float fade = Mathf.Clamp01((122 - Mathf.Abs(y - cy)) / 32f);
                var leaf = Color32.Lerp(night, Color32.Lerp(jade, patina, (float)rng.NextDouble() * .75f), fade);
                var shade = Color32.Lerp(night, jade, fade);
                for (int j = 0; j < len; j += 3)
                {
                    float u = x + vx * j, v = y + vy * j;
                    float w = 2 + 6 * Mathf.Sin(j * Mathf.PI / len);
                    for (int s = -1; s <= 1; s += 2)
                        c.Triangle(u, v, u + vx * 4, v + vy * 4,
                            u - vx * 5 - s * vy * w, v - vy * 5 + s * vx * w, s == 1 ? leaf : shade);
                }
                c.Line(x, y, x + (int)(vx * len), y + (int)(vy * len), 1, dark);
            }

            void Diamond(int x, int y, int r, Color32 col)
            {
                for (int t = -r; t <= r; t++)
                {
                    int w = r - Mathf.Abs(t);
                    c.Rect(x - w, y + t, 2 * w + 1, 1, col);
                }
            }
            for (int i = 0; i < 16; i++)
            {
                float a = i * Mathf.PI / 8;
                int x = cx + Mathf.RoundToInt(85 * Mathf.Cos(a)), y = cy + Mathf.RoundToInt(85 * Mathf.Sin(a));
                int r = i % 4 == 0 ? 8 : i % 2 == 0 ? 5 : 3;
                Diamond(x, y, r, dark);
                Diamond(x, y, r - 1, gold);
                Diamond(x, y, r - 2, bronze);
                Diamond(x, y, r / 2, i % 4 == 0 ? aqua : sun);
            }
            for (int i = 0; i < 150; i++)
            {
                int x = rng.Next(-74, 75), y = rng.Next(-74, 75);
                if (x * x + y * y >= 5300 || Mathf.Abs(x) < 23) continue;
                c.Line(cx + x, cy + y, cx + x + 1, cy + y + 2, 1, patina);
                c.Line(cx + x, cy + y, cx + x - 1, cy + y + 1, 1, moss);
            }
            for (int i = 0; i < 90; i++)
            {
                int x = rng.Next(118, 324), y = rng.Next(38, 231);
                if (Mathf.Abs(x - cx) < 35) continue;
                int r = i % 7 == 0 ? 2 : 0;
                c.Rect(x - r, y, 1 + r * 2, 1, gold);
                c.Rect(x, y - r, 1, 1 + r * 2, sun);
            }

            void Plaque(int x, int y, int w, int h, int bevel, Color32 col)
            {
                for (int row = 0; row < h; row++)
                {
                    int cut = Mathf.Max(0, bevel - Mathf.Min(row, h - row - 1));
                    c.Rect(x + cut, y + row, w - 2 * cut, 1, col);
                }
            }
            Plaque(324, 39, 140, 194, 9, night);
            Plaque(325, 40, 138, 192, 8, bronze);
            Plaque(325, 42, 138, 190, 8, gold);
            Plaque(326, 43, 136, 188, 7, dark);
            Plaque(328, 45, 132, 184, 6, jade);
            Plaque(329, 46, 130, 182, 5, Hex("#0F2D30"));
            foreach (int y in new[] { 99, 230, 43 })
            {
                c.Rect(338, y, 113, 1, y == 99 ? patina : bronze);
                Diamond(394, y, 4, dark);
                Diamond(394, y, 2, gold);
                c.Set(394, y, sun);
            }
            for (int i = 0; i < 3; i++)
            {
                int x = i == 0 ? 65 : i == 1 ? cx : 394;
                int w = i == 1 ? 75 : 48;
                c.Rect(x - w, 238, 2 * w, 1, bronze);
                Diamond(x, 238, 5, night);
                Diamond(x, 238, 3, gold);
                Diamond(x, 238, 1, sun);
            }
            return c.ToSprite("selection_field", 100f, new Vector2(.5f, .5f));
        }

        static Sprite SkillEmblem(string name)
        {
            var c = new Canvas(48, 48);
            Color32 gold = Hex("#FFBF48"), sun = Hex("#FFF0BA"), mint = Hex("#83FFCC");
            Color32 dark = Hex("#10292B"), orange = Hex("#EB7745"), blue = Hex("#4FABFF");
            c.Ellipse(24, 23, 23, 23, Hex("#06161B"));
            c.Ellipse(24, 24, 22, 22, Hex("#97532D"));
            c.Ellipse(24, 25, 22, 22, gold);
            c.Ellipse(24, 24, 20, 20, dark);
            c.Ellipse(24, 24, 18, 18, Hex("#225751"));
            c.Ellipse(24, 23, 17, 17, dark);
            c.Line(8, 39, 14, 43, 2, sun);
            switch (name)
            {
                case "Hud/emblem_comps": // sprint chevrons
                    for (int x = 12; x <= 24; x += 12)
                    {
                        c.Line(x, 33, x + 9, 24, 4, x == 12 ? orange : sun);
                        c.Line(x, 15, x + 9, 24, 4, gold);
                    }
                    break;
                case "Hud/emblem_trike":
                    for (int x = 13; x <= 27; x += 14)
                    {
                        c.Triangle(x, 18, x + 6, 38, x + 8, 18, sun);
                        c.Triangle(x + 4, 18, x + 6, 38, x + 8, 18, gold);
                    }
                    c.Triangle(20, 12, 24, 26, 28, 12, orange);
                    break;
                case "Hud/emblem_ankylo":
                case "Hud/emblem_para":
                    c.Rect(13, 22, 22, 12, gold);
                    c.Triangle(13, 23, 35, 23, 24, 10, gold);
                    c.Rect(16, 23, 16, 8, dark);
                    c.Triangle(16, 24, 32, 24, 24, 14, dark);
                    if (name == "Hud/emblem_para")
                    {
                        c.Ellipse(21, 26, 3, 3, orange);
                        c.Ellipse(27, 26, 3, 3, orange);
                        c.Triangle(18, 26, 30, 26, 24, 19, orange);
                    }
                    else c.Line(24, 17, 24, 30, 3, mint);
                    break;
                case "Hud/emblem_trex":
                    c.Line(12, 30, 34, 35, 4, orange);
                    c.Line(12, 29, 13, 16, 3, orange);
                    c.Line(13, 16, 33, 13, 4, orange);
                    for (int x = 16; x <= 30; x += 7)
                    {
                        c.Triangle(x, 30, x + 5, 31, x + 3, 23, sun);
                        c.Triangle(x, 16, x + 5, 16, x + 3, 21, gold);
                    }
                    break;
                case "Hud/emblem_dein":
                    c.Triangle(15, 17, 21, 32, 36, 37, blue);
                    c.Triangle(15, 17, 30, 22, 36, 37, blue);
                    c.Line(12, 13, 33, 34, 2, sun);
                    c.Line(22, 22, 30, 24, 1, dark);
                    break;
                case "Hud/emblem_pter":
                    for (int i = 0; i < 3; i++)
                        c.Triangle(13, 15 + i * 6, 34 + i * 2, 22 + i * 7, 21, 14 + i * 6, i == 2 ? sun : mint);
                    c.Line(14, 14, 17, 28, 3, sun);
                    break;
            }
            return c.ToSprite(name, 100f, new Vector2(.5f, .5f));
        }

        static Sprite SkillGlow()
        {
            var c = new Canvas(120, 120);
            var core = Hex("#FFF19A");
            var fringe = Hex("#FFCC50");
            for (int y = 0; y < c.H; y++)
            for (int x = 0; x < c.W; x++)
            {
                float dx = x - 59.5f, dy = y - 59.5f;
                float d = Mathf.Sqrt(dx * dx + dy * dy);
                float a = Mathf.Clamp01(1 - Mathf.Abs(d - 43) / 15);
                c.Set(x, y, new Color32(255, 165, 34, (byte)(205 * a * a)));
                if (d > 41 && d < 44) c.Set(x, y, core);
                if (d > 46 && d < 47.5f && Mathf.Cos(Mathf.Atan2(dy, dx) * 12) > .15f)
                    c.Set(x, y, fringe);
            }
            void Spark(int x, int y, int r)
            {
                var gold = Hex("#FFCE3B");
                c.Triangle(x - 2, y, x, y + r, x + 2, y, gold);
                c.Triangle(x - 2, y, x, y - r, x + 2, y, gold);
                c.Triangle(x - r + 1, y, x, y - 2, x, y + 2, gold);
                c.Triangle(x + r - 1, y, x, y - 2, x, y + 2, gold);
                c.Rect(x - 1, y - 1, 3, 3, Hex("#FFFCE7"));
            }
            Spark(22, 94, 8);
            Spark(104, 81, 6);
            Spark(14, 42, 5);
            Spark(40, 14, 4);
            return c.ToSprite("Hud/skill_glow", 120f, new Vector2(.5f, .5f));
        }

        // Transparent expression layer registered to the original 88px portraits.
        // Coordinates here run down from the top left of each painted head.
        static Sprite SkillExpression(string name)
        {
            var c = new Canvas(88, 88);
            var ink = Hex("#241421");
            var shine = Hex("#FFFADB");
            void Eye(int x, int y, float r)
            {
                y = c.H - y;
                c.Ellipse(x, y, r + 1, r + 1, ink);
                c.Ellipse(x, y, r, r, Hex("#A34618"));
                c.Ellipse(x, y - .6f, r - .5f, r - .7f, Hex("#F49523"));
                c.Ellipse(x, y - r * .39f, r * .79f, r * .56f, Hex("#FFDF68"));
                c.Ellipse(x - .7f, y, r * .53f, r * .78f, ink);
                c.Ellipse(x - r * .44f, y + r * .43f, r * .28f, r * .28f, shine);
                c.Set(x + 1, y - 2, shine);
            }
            // The upper jaw follows the existing beak. Hinge the lower jaw
            // below it, with a bright lip and tongue inside the dark opening.
            void Mouth(int tipX, int tipY, int jointX, int jointY, int gap, int bend,
                string lipColor, bool teeth = false)
            {
                var lip = Hex(lipColor);
                var throat = Hex("#59192C");
                var tongue = Hex("#E76665");
                var upper = Hex("#351326");
                var lower = Hex("#923238");
                for (int x = tipX; x <= jointX; x++)
                {
                    float t = (float)(x - tipX) / (jointX - tipX);
                    int top = 87 - Mathf.RoundToInt(Mathf.Lerp(tipY, jointY, t) + bend * 4 * t * (1 - t));
                    int depth = Mathf.RoundToInt(gap * (1 - t) * Mathf.Min(1, (x - tipX + 1) / 5f));
                    int bottom = top - depth;
                    c.Rect(x, bottom - 1, 1, depth + 2, ink);
                    if (depth < 3) continue;
                    c.Rect(x, bottom + 1, 1, depth - 1, throat);
                    c.Set(x, bottom, lip);
                    c.Set(x, top - 1, upper);
                    if (depth >= 5)
                    {
                        c.Rect(x, bottom + 1, 1, 2, lower);
                        if (t > .15f) c.Set(x, bottom + 2, tongue);
                    }
                    if (teeth && depth > 4 && (x - tipX) % 5 < 3)
                        c.Rect(x, top - 2, 1, 2, shine);
                    if (teeth && depth > 5 && (x - tipX) % 5 == 1) c.Set(x, top - 3, shine);
                }
            }
            switch (name)
            {
                case "Hud/active_comps":
                    Eye(41, 41, 5.5f);
                    Mouth(9, 66, 43, 51, 10, 0, "#E8AB6F");
                    break;
                case "Hud/active_trike":
                    Eye(40, 41, 4.5f);
                    Eye(19, 41, 2.7f);
                    Mouth(25, 64, 48, 57, 9, 2, "#C28B36");
                    break;
                case "Hud/active_ankylo":
                    Eye(49, 37, 4.8f);
                    Mouth(23, 62, 55, 57, 10, 1, "#D28A46");
                    break;
                case "Hud/active_dein":
                    Eye(44, 35, 5.6f);
                    Mouth(12, 61, 51, 42, 13, 4, "#FFDFB8", true);
                    break;
                case "Hud/active_trex":
                    Eye(41, 31, 6.8f);
                    Mouth(9, 59, 43, 48, 14, 3, "#F6994E", true);
                    break;
                case "Hud/active_pter":
                    Eye(55, 34, 4.5f);
                    Mouth(6, 75, 57, 43, 10, 3, "#F6A32D");
                    break;
                case "Hud/active_para":
                    Eye(39, 40, 5);
                    Mouth(7, 62, 43, 52, 9, 1, "#FFB868");
                    break;
            }
            return c.ToSprite(name, 88f, new Vector2(.5f, .5f));
        }

        static Sprite StaminaFrame()
        {
            var c = new Canvas(116, 14);
            Color32 ink = Hex("#19171B"), trim = Hex("#9F6436"), gold = Hex("#FFCA63");
            // Stepped corners match the dark wooden HUD counters.
            c.Rect(0, 3, 116, 8, ink);
            c.Rect(2, 1, 112, 12, ink);
            c.Rect(1, 4, 114, 6, trim);
            c.Rect(3, 2, 110, 10, trim);
            c.Rect(3, 11, 110, 1, gold);
            c.Rect(2, 4, 112, 6, ink);
            c.Rect(4, 3, 108, 8, ink);
            c.Rect(13, 4, 82, 6, new Color32(0, 0, 0, 0));
            c.Rect(13, 9, 82, 1, new Color32(255, 255, 212, 100));
            c.Rect(13, 4, 82, 1, new Color32(37, 24, 17, 100));
            for (int x = 29; x < 94; x += 16)
                c.Rect(x, 4, 1, 6, new Color32(25, 23, 27, 100));
            c.Triangle(8, 13, 3, 6, 8, 6, gold);
            c.Triangle(6, 8, 11, 8, 5, 1, gold);
            c.Line(6, 8, 8, 11, 1, Hex("#FFF3AA"));
            return c.ToSprite("Hud/stamina", 116f, new Vector2(.5f, .5f));
        }

        // Transparent layer over the existing 44px empty quiver badge.
        static Sprite QuiverFeathers(string name, int count, bool blue)
        {
            var c = new Canvas(44, 44);
            Color32 edge = Hex("#101F36"), tip = Hex(blue ? "#77DEFF" : "#FFFFFF");
            Color32 shade = Hex(blue ? "#2066D0" : "#BFD8E3");
            void Fletching(int x, int y)
            {
                c.Line(x, y, x + 5, y - 10, 5, edge);
                c.Line(x, y, x + 4, y - 8, 3, shade);
                c.Line(x - 1, y, x + 3, y - 8, 1, tip);
                c.Line(x + 1, y + 1, x + 5, y - 7, 1, tip);
                c.Line(x + 3, y - 6, x + 5, y - 10, 1, Hex("#E6B763"));
            }
            if (count >= 3) Fletching(10, 37);
            if (count >= 1) Fletching(15, 41);
            if (count >= 2) Fletching(21, 41);
            return c.ToSprite(name, 44f, new Vector2(.5f, .5f));
        }

        static Sprite ArrowArt()
        {
            var c = new Canvas(18, 6);
            Color32 shaft = Hex("#8A6A42"), head = Hex("#D8D8D8"), fletch = Hex("#F3FBFF");
            c.Rect(1, 2, 13, 2, shaft);
            c.Triangle(17, 3, 12, 0, 12, 6, head);
            c.Rect(1, 0, 2, 2, fletch);
            c.Rect(1, 4, 2, 2, fletch);
            return c.ToSprite("arrow", 26f, new Vector2(.5f, .5f));
        }

        static Sprite Feather()
        {
            var c = new Canvas(15, 27);
            Color32 edge = Hex("#0B1635");
            Color32 vane = Hex("#2066D0");
            Color32 shade = Hex("#132D69");
            Color32 quill = Hex("#8EDEFF");
            c.Triangle(8, 26, 1, 15, 4, 5, edge);
            c.Triangle(8, 26, 13, 19, 11, 8, edge);
            c.Triangle(4, 5, 8, 26, 11, 8, edge);
            c.Triangle(8, 24, 3, 15, 5, 8, vane);
            c.Triangle(8, 24, 11, 18, 7, 8, shade);
            c.Triangle(4, 14, 1, 10, 5, 7, edge);
            c.Line(6, 2, 8, 22, 1, quill);
            c.Line(6, 12, 4, 16, 1, quill);
            c.Line(7, 17, 10, 20, 1, vane);
            return c.ToSprite("feather_hostile", 24f, new Vector2(.5f, .5f));
        }

        static Sprite Poop()
        {
            var c = new Canvas(24, 20);
            Color32 edge = Hex("#362326"), brown = Hex("#875136"), light = Hex("#CB8550");
            c.Ellipse(12, 6, 8, 4, edge);
            c.Ellipse(12, 6, 7, 3, brown);
            c.Ellipse(12, 9, 6, 4, edge);
            c.Ellipse(12, 9, 5, 3, brown);
            c.Ellipse(11, 12, 4, 3, edge);
            c.Ellipse(11, 12, 3, 2, light);
            c.Triangle(9, 13, 14, 17, 13, 12, Hex("#FFF1C9"));
            c.Line(8, 9, 11, 10, 1, light);
            c.Rect(6, 6, 3, 1, light);
            c.Rect(2, 8, 2, 2, edge);
            c.Rect(20, 4, 3, 2, brown);
            return c.ToSprite("poop", 22f, new Vector2(.5f, .3f));
        }

        static Sprite PoopShadow()
        {
            var c = new Canvas(24, 20);
            c.Ellipse(12, 6, 8, 4, new Color32(17, 25, 12, 88));
            c.Ellipse(12, 6, 7, 3, new Color32(17, 25, 12, 152));
            return c.ToSprite("poop_shadow", 22f, new Vector2(.5f, .3f));
        }

        static Sprite GrassTuft()
        {
            var c = new Canvas(36, 24);
            c.Ellipse(18, 5, 15, 4, Hex("#244822"));
            for (int i = 0; i < 13; i++)
            {
                int x = 6 + i * 2, tip = x + (i % 3 - 1) * 5;
                int y = 12 + (i * 7 % 11);
                c.Triangle(x - 4, 4, tip, y, x + 3, 5, Hex("#184E32"));
                c.Triangle(x - 2, 5, tip, y - 2, x + 2, 5, Hex("#398449"));
                c.Line(x, 6, tip, y - 3, 1, Hex(i % 2 == 0 ? "#ACD958" : "#69B84E"));
            }
            for (int i = 0; i < 7; i++)
                c.Triangle(3 + i * 4, 3, 1 + i * 5, 9 + i % 3, 9 + i * 4, 3, Hex("#78AF3C"));
            return c.ToSprite("grass_tuft", 20f, new Vector2(.5f, .33f));
        }

        static Sprite Footprint()
        {
            var c = new Canvas(20, 26);
            Color32 pit = Hex("#315B26"), rim = Hex("#22401A"), pad = Hex("#1C3517");
            c.Ellipse(10f, 8f, 5.5f, 5.5f, rim);
            c.Ellipse(10f, 8f, 4.6f, 4.6f, pit);
            for (int i = 0; i < 3; i++)
            {
                float a = (i - 1) * .7f - 1.5708f;
                float tx = 10 + Mathf.Cos(a) * 9f, ty = 17 + Mathf.Sin(a) * 7f;
                c.Ellipse(tx, ty, 2.6f, 3.4f, rim);
                c.Ellipse(tx, ty, 1.9f, 2.6f, pad);
            }
            return c.ToSprite("footprint", 20f, new Vector2(.5f, .5f));
        }

        static Sprite Lightning()
        {
            var c = new Canvas(28, 30);
            Color32 edge = Hex("#633915"), gold = Hex("#FFC239"), shine = Hex("#FFF2AD");
            c.Ellipse(14f, 15f, 13f, 13f, new Color32(248, 188, 65, 32));
            c.Triangle(6, 13, 15, 27, 24, 27, gold);
            c.Triangle(6, 13, 24, 27, 17, 17, gold);
            c.Triangle(6, 13, 17, 17, 12, 13, gold);
            c.Triangle(17, 17, 23, 17, 8, 2, gold);
            c.Triangle(17, 17, 8, 2, 12, 13, gold);
            c.Line(15, 27, 24, 27, 2, edge);
            c.Line(24, 27, 17, 17, 2, edge);
            c.Line(17, 17, 23, 17, 2, edge);
            c.Line(23, 17, 8, 2, 2, edge);
            c.Line(8, 2, 12, 13, 2, edge);
            c.Line(12, 13, 6, 13, 2, edge);
            c.Line(6, 13, 15, 27, 2, edge);
            c.Line(16, 24, 10, 15, 2, shine);
            c.Line(2, 21, 6, 21, 1, shine);
            c.Line(4, 19, 4, 23, 1, shine);
            c.Line(20, 6, 24, 6, 1, shine);
            c.Line(22, 4, 22, 8, 1, shine);
            return c.ToSprite("lightning", 18f, new Vector2(.5f, .5f));
        }

        static Sprite DizzyStars()
        {
            var c = new Canvas(44, 20);
            void Star(int x, int y, int s)
            {
                for (int r = s; r >= s - 1; r--)
                {
                    Color32 ink = Hex(r == s ? "#7A3A13" : "#FFDB36");
                    c.Triangle(x, y + r, x - r * .7f, y - r * .8f, x + r, y + r * .25f, ink);
                    c.Triangle(x, y + r, x + r * .7f, y - r * .8f, x - r, y + r * .25f, ink);
                }
                c.Rect(x - 2, y, 2, 2, Hex("#FFFFE4"));
            }
            Star(7, 8, 6);
            Star(22, 12, 8);
            Star(37, 8, 6);
            return c.ToSprite("dizzy_stars", 23f, new Vector2(.5f, .5f));
        }

        static Sprite ChargeImpact()
        {
            var c = new Canvas(64, 64);
            var stream = new Color32(47, 132, 238, 90);
            var wave = new Color32(78, 190, 255, 164);
            var rim = new Color32(170, 229, 255, 220);
            var gleam = new Color32(224, 249, 255, 235);
            // Build a bow wave which opens into two tapered trails behind the head.
            for (int side = -1; side <= 1; side += 2)
            {
                c.Triangle(32, 58, 32 - side * 25, 40, 32 - side * 29, 3, stream);
                c.Triangle(32, 56, 32 - side * 20, 43, 32 - side * 26, 15, wave);
                c.Line(32, 57, 32 - side * 15, 52, 4, rim);
                c.Line(32 - side * 15, 52, 32 - side * 23, 43, 3, rim);
                c.Line(32 - side * 23, 43, 32 - side * 29, 25, 2, wave);
                c.Line(32 - side * 25, 37, 32 - side * 31, 17, 1, rim);
            }
            c.Line(25, 56, 39, 56, 2, gleam);
            return c.ToSprite("charge_impact", 36f, new Vector2(.5f, .65f));
        }

        static Sprite Mushroom(bool blue)
        {
            var c = new Canvas(34, 28);
            Color32 edge = Hex(blue ? "#10254A" : "#511B29");
            Color32 dark = Hex(blue ? "#154BBE" : "#AE2034");
            Color32 cap = Hex(blue ? "#319AFF" : "#F64237");
            Color32 cream = Hex("#FFF6D6");
            void Cap(int x, int y, int r)
            {
                c.Rect(x - 3, y - r, 6, r, edge);
                c.Rect(x - 2, y - r + 1, 4, r, Hex("#DBB180"));
                c.Rect(x - 2, y - r + 1, 2, r - 1, cream);
                c.Ellipse(x, y, r, r * .74f, edge);
                c.Ellipse(x, y, r - 1, r * .74f - 1, dark);
                c.Ellipse(x, y + 1, r - 1, r * .55f, cap);
                c.Ellipse(x - r * .37f, y + 2, r * .23f, r * .19f, cream);
                c.Rect(x + 1, y + 3, 2, 2, cream);
                c.Rect(x + r / 2, y, 2, 2, cream);
            }
            c.Ellipse(17, 4, 14, 3, Hex("#285331"));
            Cap(17, 18, 10);
            Cap(7, 10, 7);
            Cap(26, 9, 7);
            return c.ToSprite(blue ? "turn_pickup" : "mushroom", 20f, new Vector2(.5f, .45f));
        }

        static Sprite Spring()
        {
            var c = new Canvas(28, 28);
            Color32 rim = Hex("#143F30"), leaf = Hex("#58B646"), tip = Hex("#D4F45B");
            c.Ellipse(14, 5, 12, 4, rim);
            for (int side = -1; side <= 1; side += 2)
            {
                c.Triangle(14, 3, 14 + side * 13, 15, 14 + side * 9, 4, leaf);
                c.Line(14, 4, 14 + side * 11, 12, 1, tip);
            }
            for (int i = 0; i < 3; i++)
            {
                int y = 7 + i * 4;
                c.Line(9, y, 19, y + 2, 4, rim);
                c.Line(9, y, 19, y + 2, 2, Hex("#F4B642"));
            }
            c.Ellipse(14, 19, 11, 5, rim);
            c.Ellipse(14, 20, 10, 3, leaf);
            c.Line(9, 20, 14, 24, 3, tip);
            c.Line(14, 24, 19, 20, 3, tip);
            return c.ToSprite("spring", 20f, new Vector2(.5f, .5f));
        }

        static Sprite LifeFruit()
        {
            var c = new Canvas(24, 26);
            c.Line(12, 15, 14, 22, 2, Hex("#63361F"));
            c.Ellipse(17, 22, 5, 2, Hex("#68C446"));
            for (int i = 0; i < 2; i++)
            {
                Color32 ink = Hex(i == 0 ? "#641E36" : "#FF4750");
                c.Ellipse(8, 14, 6 - i, 6 - i, ink);
                c.Ellipse(16, 14, 6 - i, 6 - i, ink);
                c.Triangle(2 + i, 14, 22 - i, 14, 12, 1 + 2 * i, ink);
            }
            Color32 white = Hex("#FFFADC"), inset = Hex("#A2163D");
            c.Rect(9, 7, 6, 11, inset);
            c.Rect(6, 10, 12, 5, inset);
            c.Rect(10, 8, 4, 9, white);
            c.Rect(7, 11, 10, 3, white);
            c.Rect(5, 16, 2, 1, white);
            return c.ToSprite("fruit_life", 20f, new Vector2(.5f, .5f));
        }

        static Sprite EnergyFruit()
        {
            var c = new Canvas(24, 28);
            c.Triangle(7, 17, 4, 26, 15, 19, Hex("#428F4C"));
            c.Triangle(11, 19, 14, 28, 17, 18, Hex("#A3E240"));
            c.Triangle(12, 17, 22, 24, 18, 16, Hex("#57B64C"));
            c.Ellipse(12, 11, 9, 11, Hex("#76381B"));
            c.Ellipse(12, 11, 8, 10, Hex("#EF831A"));
            c.Ellipse(11, 13, 6, 7, Hex("#FFCB36"));
            Color32 bolt = Hex("#FFFECD"), shadow = Hex("#954218");
            c.Triangle(15, 21, 5, 9, 14, 9, shadow);
            c.Triangle(10, 14, 19, 14, 8, 2, shadow);
            c.Triangle(14, 20, 7, 10, 13, 10, bolt);
            c.Triangle(11, 13, 17, 13, 9, 3, bolt);
            return c.ToSprite("fruit_energy", 20f, new Vector2(.5f, .5f));
        }

        static Sprite Rope()
        {
            var c = new Canvas(18, 18);
            Color32 rope = Hex("#D8B26A"), knot = Hex("#8A6A42");
            c.Ellipse(9f, 9f, 7f, 7f, rope);
            c.Ellipse(9f, 9f, 4.6f, 4.6f, new Color32(0, 0, 0, 0));
            c.Rect(7, 0, 4, 4, knot);
            return c.ToSprite("rope_prompt", 20f, new Vector2(.5f, .5f));
        }

        // Faint ground ring marking a sleeping mount's K-mount radius
        // (反馈1: 圆圈范围内都能换乘). 256 px @ 256 ppu = 1 world unit wide,
        // Lua scales it to 2 * C.mount.range.
        static Sprite MountRing()
        {
            var c = new Canvas(256, 256);
            var rim = new Color32(27, 74, 63, 160);
            var glint = new Color32(255, 240, 151, 204);
            for (int y = 0; y < c.H; y++)
                for (int x = 0; x < c.W; x++)
                {
                    float dx = x - 127.5f, dy = y - 127.5f;
                    float d = Mathf.Sqrt(dx * dx + dy * dy);
                    if (d > 128f || d < 116f) continue;
                    bool dash = Mathf.Cos(Mathf.Atan2(dy, dx) * 24) > .25f;
                    if (d >= 126.5f) c.Set(x, y, rim);
                    else if (d >= 124.5f) c.Set(x, y, new Color32(106, 248, 213, 192));
                    else if (d >= 122f && dash) c.Set(x, y, glint);
                    else c.Set(x, y, new Color32(56, 224, 179, (byte)((d - 116) * 8)));
                }
            return c.ToSprite("mount_ring", 256f, new Vector2(.5f, .5f));
        }

        // ------------------------------------------------------------------ ground

        // Ground tiles are pixel recreations of the three reference biomes:
        // grass (the everywhere default), fern ground (a lighter, rosette-covered
        // grass) and swamp (dark teal pools with mint glints). Everything wraps
        // at the 32 px tile border so the repeating texture has no seams.
        const int GroundTileSize = 32;

        static Sprite GroundGrass()
        {
            var c = new Canvas(GroundTileSize, GroundTileSize);
            var rng = new Rng(0x85EBCA6Bu);
            Color32 baseCol = Hex("#4C7A2B");
            Color32 dark = Hex("#3E6A2B");
            Color32 deep = Hex("#2D5428");
            Color32 mid = Hex("#56842B");
            // Keep the field readable without bright speckles that look like
            // white dots once the 32 px tile is repeated across the screen.
            Color32 light = Hex("#5C872C");
            Color32 pale = Hex("#6A9134");
            c.Rect(0, 0, GroundTileSize, GroundTileSize, baseCol);

            // fine mottled speckle (the reference grass is noisy at pixel scale)
            for (int i = 0; i < 190; i++)
            {
                int x = rng.Range(0, GroundTileSize - 1);
                int y = rng.Range(0, GroundTileSize - 1);
                int roll = rng.Range(0, 11);
                Color32 col = roll < 6 ? dark : roll < 10 ? mid : light;
                TSet(c, x, y, col);
            }

            // soft darker clumps a few pixels across
            for (int i = 0; i < 9; i++)
            {
                float x = rng.Range(0f, GroundTileSize);
                float y = rng.Range(0f, GroundTileSize);
                float rx = rng.Range(1.4f, 3.6f);
                float ry = rng.Range(1.1f, 2.6f);
                TEllipse(c, x, y, rx, ry, dark);
                TEllipse(c, x - .6f, y + .8f, rx * .45f, ry * .45f, deep);
            }

            // short light blades scattered through the field
            for (int i = 0; i < 10; i++)
            {
                int x = rng.Range(0, GroundTileSize - 1);
                int y = rng.Range(0, GroundTileSize - 1);
                TSet(c, x, y, light);
                if (rng.Float() < .45f) TSet(c, x, y + 1, pale);
            }

            // reference tuft row: dark blades standing along the bottom edge
            for (int i = 0; i < 12; i++)
            {
                int x = rng.Range(0, GroundTileSize - 1);
                int h = rng.Range(2, 6);
                int lean = rng.Range(-1, 1);
                Color32 col = rng.Float() < .55f ? deep : dark;
                for (int k = 0; k < h; k++)
                {
                    int xx = x + Mathf.RoundToInt(lean * (k / (float)h));
                    TSet(c, xx, k, col);
                    if (k > 1 && rng.Float() < .3f) TSet(c, xx + 1, k, mid);
                }
            }
            return GroundSprite(c, "ground_grass");
        }

        static Sprite GroundFern()
        {
            var c = new Canvas(GroundTileSize, GroundTileSize);
            var rng = new Rng(0x27D4EB2Fu);
            Color32 baseCol = Hex("#4A7A2B");
            Color32 dark = Hex("#3A6228");
            Color32 deep = Hex("#2A4B26");
            Color32 mid = Hex("#56842B");
            Color32 light = Hex("#6C9634");
            Color32 fernDark = Hex("#22411F");
            Color32 fernMid = Hex("#2C4D2A");
            Color32 fernLight = Hex("#3E6A2C");
            Color32 spore = Hex("#C0A047");
            Color32 sporeLit = Hex("#E0C675");
            c.Rect(0, 0, GroundTileSize, GroundTileSize, baseCol);

            for (int i = 0; i < 150; i++)
            {
                int x = rng.Range(0, GroundTileSize - 1);
                int y = rng.Range(0, GroundTileSize - 1);
                int roll = rng.Range(0, 10);
                TSet(c, x, y, roll < 4 ? dark : roll < 7 ? mid : roll < 9 ? light : deep);
            }
            for (int i = 0; i < 6; i++)
            {
                float x = rng.Range(0f, GroundTileSize);
                float y = rng.Range(0f, GroundTileSize);
                TEllipse(c, x, y, rng.Range(1.2f, 3f), rng.Range(1f, 2.2f), dark);
            }

            // fern rosettes: a dark disc with radiating fronds and small leaflets
            for (int f = 0; f < 5; f++)
            {
                float cx = rng.Range(1f, GroundTileSize - 1f);
                float cy = rng.Range(3f, GroundTileSize - 3f);
                float r = rng.Range(3.2f, 5.2f);
                TEllipse(c, cx, cy, r * .8f, r * .62f, fernDark);
                for (int b = 0; b < 7; b++)
                {
                    float a = (b / 7f) * Mathf.PI * 2f + rng.Range(-.12f, .12f);
                    float len = r * rng.Range(.72f, 1f);
                    float ex = cx + Mathf.Cos(a) * len;
                    float ey = cy + Mathf.Sin(a) * len * .78f;
                    TLine(c, cx, cy, ex, ey, b % 2 == 0 ? fernMid : fernLight);
                    for (int s = 2; s < (int)len; s += 2)
                    {
                        float t = s / len;
                        float lx = Mathf.Lerp(cx, ex, t);
                        float ly = Mathf.Lerp(cy, ey, t);
                        float off = 1.1f * (1f - t) + .35f;
                        TSet(c, Mathf.RoundToInt(lx + Mathf.Cos(a + 1.2f) * off),
                            Mathf.RoundToInt(ly + Mathf.Sin(a + 1.2f) * off * .7f), fernDark);
                        TSet(c, Mathf.RoundToInt(lx - Mathf.Cos(a + 1.2f) * off),
                            Mathf.RoundToInt(ly - Mathf.Sin(a + 1.2f) * off * .7f), fernDark);
                    }
                }
                // gold spore clusters
                if (rng.Float() < .6f)
                {
                    int sx = Mathf.RoundToInt(cx + rng.Range(-1f, 1f));
                    int sy = Mathf.RoundToInt(cy + rng.Range(0f, 2f));
                    TSet(c, sx, sy, spore);
                    TSet(c, sx + 1, sy + 1, sporeLit);
                    if (rng.Float() < .5f) TSet(c, sx, sy + 1, sporeLit);
                }
            }

            return GroundSprite(c, "ground_fern");
        }

        static Sprite GroundSwamp()
        {
            var c = new Canvas(GroundTileSize, GroundTileSize);
            var rng = new Rng(0x9E3779B9u);
            Color32 baseCol = Hex("#3D5241");
            Color32 darkMoss = Hex("#314740");
            Color32 moss = Hex("#435C45");
            Color32 mossLit = Hex("#4E684D");
            Color32 water = Hex("#2D3C3C");
            Color32 waterDeep = Hex("#212F30");
            Color32 rim = Hex("#19262A");
            Color32 mint = Hex("#79A7A7");
            Color32 mintLit = Hex("#8AB2B1");
            Color32 blue = Hex("#4A6B72");
            Color32 blueLit = Hex("#76A7AC");
            Color32 reed = Hex("#6B8A52");
            c.Rect(0, 0, GroundTileSize, GroundTileSize, baseCol);

            // mossy, silty mottling
            for (int i = 0; i < 170; i++)
            {
                int x = rng.Range(0, GroundTileSize - 1);
                int y = rng.Range(0, GroundTileSize - 1);
                int roll = rng.Range(0, 12);
                Color32 col = roll < 4 ? darkMoss : roll < 7 ? moss
                    : roll < 9 ? mossLit : roll < 11 ? mint : blue;
                TSet(c, x, y, col);
            }
            for (int i = 0; i < 10; i++)
            {
                float x = rng.Range(0f, GroundTileSize);
                float y = rng.Range(0f, GroundTileSize);
                TEllipse(c, x, y, rng.Range(1.2f, 3.2f), rng.Range(1f, 2.4f),
                    rng.Float() < .6f ? darkMoss : moss);
            }

            // murky pools: dark core, black rim, mint/blue glints along the edge
            for (int i = 0; i < 3; i++)
            {
                float cx = rng.Range(2f, GroundTileSize - 2f);
                float cy = rng.Range(2f, GroundTileSize - 2f);
                float rx = rng.Range(3.2f, 6.4f);
                float ry = rng.Range(2.2f, 4.4f);
                TEllipse(c, cx, cy, rx + .8f, ry + .8f, rim);
                TEllipse(c, cx, cy, rx, ry, waterDeep);
                TEllipse(c, cx - .8f, cy + .8f, rx * .66f, ry * .6f, water);
                for (int g = 0; g < 8; g++)
                {
                    float a = rng.Range(0f, Mathf.PI * 2f);
                    float d = rng.Range(.55f, .95f);
                    int gx = Mathf.RoundToInt(cx + Mathf.Cos(a) * rx * d);
                    int gy = Mathf.RoundToInt(cy + Mathf.Sin(a) * ry * d);
                    TSet(c, gx, gy, rng.Float() < .6f ? mint : blue);
                    if (rng.Float() < .4f)
                        TSet(c, gx + 1, gy, rng.Float() < .5f ? mintLit : blueLit);
                }
                for (int g = 0; g < 3; g++)
                    TSet(c, Mathf.RoundToInt(cx + rng.Range(-rx * .4f, rx * .4f)),
                        Mathf.RoundToInt(cy + rng.Range(-ry * .4f, ry * .4f)), moss);
            }

            // a few reed stems
            for (int i = 0; i < 7; i++)
            {
                int x = rng.Range(0, GroundTileSize - 1);
                int y = rng.Range(0, GroundTileSize - 6);
                int h = rng.Range(2, 4);
                for (int k = 0; k < h; k++) TSet(c, x, y + k, reed);
                TSet(c, x, y + h, mossLit);
                if (rng.Float() < .4f) TSet(c, x + 1, y + 1, darkMoss);
            }
            return GroundSprite(c, "ground_swamp");
        }

        static Sprite GroundPath()
        {
            var c = new Canvas(GroundTileSize, GroundTileSize);
            var rng = new Rng(0x9E3779B9u);
            Color32 baseCol = Hex("#6B5530");
            Color32 dark = Hex("#5B4728");
            Color32 light = Hex("#8D7444");
            c.Rect(0, 0, GroundTileSize, GroundTileSize, baseCol);
            for (int i = 0; i < 90; i++)
            {
                int x = rng.Range(0, GroundTileSize - 1);
                int y = rng.Range(0, GroundTileSize - 1);
                TSet(c, x, y, i % 3 == 0 ? light : dark);
            }
            for (int i = 0; i < 5; i++)
            {
                float x = rng.Range(0f, GroundTileSize);
                float y = rng.Range(0f, GroundTileSize);
                TEllipse(c, x, y, 1.8f, 1.3f, Hex("#4E3E23"));
                TEllipse(c, x - .5f, y + .5f, .9f, .6f, light);
            }
            return GroundSprite(c, "ground_path");
        }

        static Sprite GroundSprite(Canvas c, string name)
        {
            Sprite s = c.ToSprite(name, 16f, new Vector2(.5f, .5f));
            s.texture.wrapMode = TextureWrapMode.Repeat;
            return s;
        }

        // ------------------------------------------------------------- terrain patches

        static readonly Dictionary<string, Texture2D> PatchCache = new Dictionary<string, Texture2D>();

        /// <summary>
        /// Uses a whole painted patch for each biome variant. The procedural
        /// tiles supply the fallback for projects with missing terrain art.
        /// </summary>
        public static Texture2D GroundPatch(string kind, int tilesX, int tilesY, int variant)
        {
            if (kind != "fern" && kind != "swamp") kind = "fern";
            tilesX = Mathf.Clamp(tilesX, 1, 12);
            tilesY = Mathf.Clamp(tilesY, 1, 12);
            variant &= 3;
            string artKey = "terrain_" + kind + "_" + variant;
            if (!PatchCache.TryGetValue(artKey, out Texture2D painted))
            {
                painted = Resources.Load<Texture2D>("Dino/" + artKey);
                PatchCache[artKey] = painted;
            }
            if (painted != null) return painted;

            string key = kind + ":" + tilesX + "x" + tilesY + ":" + variant;
            if (PatchCache.TryGetValue(key, out Texture2D cached)) return cached;

            Sprite tile = Get("ground_" + kind);
            Color32[] src = tile.texture.GetPixels32();
            int tw = tile.texture.width;
            int th = tile.texture.height;
            int w = tw * tilesX;
            int h = th * tilesY;
            var px = new Color32[w * h];
            uint seed = (uint)(variant * 0x9E3779B9 + tilesX * 7919 + tilesY * 104729
                + (kind == "swamp" ? 17 : 0));
            var rng = new Rng(seed);
            float phase = rng.Range(0f, 100f);
            float opacity = kind == "fern" ? .52f : .85f;
            for (int row = 0; row < tilesY; row++)
            {
                for (int col = 0; col < tilesX; col++)
                {
                    // Different slices of the biome tile keep rosettes and pools
                    // from marching in rows across a large ground patch.
                    int offsetX = rng.Range(0, tw - 1);
                    int offsetY = rng.Range(0, th - 1);
                    for (int y = 0; y < th; y++)
                    {
                        int py = row * th + y;
                        float v = 2f * (py + .5f) / h - 1f;
                        for (int x = 0; x < tw; x++)
                        {
                            int ix = col * tw + x;
                            float u = 2f * (ix + .5f) / w - 1f;
                            float noise = Mathf.PerlinNoise(phase + 2.4f * u, phase + 2.4f * v);
                            float cover = Mathf.Clamp01((.65f + .34f * noise - u * u - v * v) * 3.5f);
                            if (cover == 0f) continue;
                            Color32 color = src[((y + offsetY) % th) * tw + (x + offsetX) % tw];
                            color.a = (byte)(color.a * cover * opacity * (.6f + .4f * noise));
                            px[py * w + ix] = color;
                        }
                    }
                }
            }

            var tex = new Texture2D(w, h, TextureFormat.RGBA32, false)
            {
                name = "terrain_" + key,
                filterMode = FilterMode.Point,
                wrapMode = TextureWrapMode.Clamp,
            };
            tex.SetPixels32(px);
            tex.Apply(false, false);
            PatchCache[key] = tex;
            return tex;
        }

        // ------------------------------------------------ tile helpers (wrapping)

        static void TSet(Canvas c, int x, int y, Color32 col)
        {
            x %= GroundTileSize; if (x < 0) x += GroundTileSize;
            y %= GroundTileSize; if (y < 0) y += GroundTileSize;
            c.Set(x, y, col);
        }

        static void TEllipse(Canvas c, float cx, float cy, float rx, float ry, Color32 col)
        {
            if (rx <= 0f || ry <= 0f) return;
            for (int y = Mathf.FloorToInt(cy - ry); y <= Mathf.CeilToInt(cy + ry); y++)
                for (int x = Mathf.FloorToInt(cx - rx); x <= Mathf.CeilToInt(cx + rx); x++)
                {
                    float dx = (x + .5f - cx) / rx;
                    float dy = (y + .5f - cy) / ry;
                    if (dx * dx + dy * dy <= 1f) TSet(c, x, y, col);
                }
        }

        static void TLine(Canvas c, float x0, float y0, float x1, float y1, Color32 col)
        {
            int steps = Mathf.CeilToInt(Mathf.Max(Mathf.Abs(x1 - x0), Mathf.Abs(y1 - y0)));
            if (steps <= 0)
            {
                TSet(c, Mathf.RoundToInt(x0), Mathf.RoundToInt(y0), col);
                return;
            }
            for (int i = 0; i <= steps; i++)
            {
                float t = i / (float)steps;
                TSet(c, Mathf.RoundToInt(Mathf.Lerp(x0, x1, t)),
                    Mathf.RoundToInt(Mathf.Lerp(y0, y1, t)), col);
            }
        }

        // Small deterministic LCG so every tile/patch is identical per seed in
        // both the editor and a player build.
        struct Rng
        {
            uint _s;
            public Rng(uint seed) { _s = seed == 0u ? 1u : seed; }
            public uint Next() { _s = _s * 1664525u + 1013904223u; return _s; }
            public float Float() { return (Next() >> 8) * (1f / 16777216f); }
            public float Range(float a, float b) { return a + (b - a) * Float(); }
            public int Range(int a, int b) { return a + (int)(Next() % (uint)(b - a + 1)); }
        }

        static Sprite Missing()
        {
            var c = new Canvas(16, 16);
            Color32 a = Hex("#FF00FF");
            Color32 b = Hex("#101010");
            for (int y = 0; y < 16; y++)
                for (int x = 0; x < 16; x++)
                    c.Set(x, y, ((x / 4 + y / 4) % 2 == 0) ? a : b);
            return c.ToSprite("missing", 16f, new Vector2(.5f, .5f));
        }

        // ------------------------------------------------------------------ helpers

        static Color32 Hex(string hex)
        {
            ColorUtility.TryParseHtmlString(hex, out Color c);
            return c;
        }

        class Canvas
        {
            public readonly int W;
            public readonly int H;
            readonly Color32[] _px;

            public Canvas(int w, int h)
            {
                W = w;
                H = h;
                _px = new Color32[w * h];
                for (int i = 0; i < _px.Length; i++) _px[i] = new Color32(0, 0, 0, 0);
            }

            public void Set(int x, int y, Color32 c)
            {
                if (x < 0 || y < 0 || x >= W || y >= H) return;
                _px[y * W + x] = c;
            }

            public void Rect(int x, int y, int w, int h, Color32 c)
            {
                for (int yy = y; yy < y + h; yy++)
                    for (int xx = x; xx < x + w; xx++)
                        Set(xx, yy, c);
            }

            public void Ellipse(float cx, float cy, float rx, float ry, Color32 c)
            {
                if (rx <= 0 || ry <= 0) return;
                for (int y = Mathf.FloorToInt(cy - ry); y <= Mathf.CeilToInt(cy + ry); y++)
                {
                    for (int x = Mathf.FloorToInt(cx - rx); x <= Mathf.CeilToInt(cx + rx); x++)
                    {
                        float dx = (x + .5f - cx) / rx;
                        float dy = (y + .5f - cy) / ry;
                        if (dx * dx + dy * dy <= 1f) Set(x, y, c);
                    }
                }
            }

            public void Line(int x0, int y0, int x1, int y1, int thick, Color32 c)
            {
                int dx = Mathf.Abs(x1 - x0), sx = x0 < x1 ? 1 : -1;
                int dy = -Mathf.Abs(y1 - y0), sy = y0 < y1 ? 1 : -1;
                int err = dx + dy;
                while (true)
                {
                    for (int oy = 0; oy < thick; oy++)
                        for (int ox = 0; ox < thick; ox++)
                            Set(x0 + ox - thick / 2, y0 + oy - thick / 2, c);
                    if (x0 == x1 && y0 == y1) break;
                    int e2 = err * 2;
                    if (e2 >= dy) { err += dy; x0 += sx; }
                    if (e2 <= dx) { err += dx; y0 += sy; }
                }
            }

            public void Triangle(float ax, float ay, float bx, float by, float cx, float cy, Color32 col)
            {
                int minX = Mathf.FloorToInt(Mathf.Min(ax, Mathf.Min(bx, cx)));
                int maxX = Mathf.CeilToInt(Mathf.Max(ax, Mathf.Max(bx, cx)));
                int minY = Mathf.FloorToInt(Mathf.Min(ay, Mathf.Min(by, cy)));
                int maxY = Mathf.CeilToInt(Mathf.Max(ay, Mathf.Max(by, cy)));
                float d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy);
                if (Mathf.Abs(d) < .0001f) return;
                for (int y = minY; y <= maxY; y++)
                {
                    for (int x = minX; x <= maxX; x++)
                    {
                        float px = x + .5f, py = y + .5f;
                        float a = ((by - cy) * (px - cx) + (cx - bx) * (py - cy)) / d;
                        float b = ((cy - ay) * (px - cx) + (ax - cx) * (py - cy)) / d;
                        float c = 1f - a - b;
                        if (a >= -.05f && b >= -.05f && c >= -.05f) Set(x, y, col);
                    }
                }
            }

            public Texture2D ToTexture(string name)
            {
                var tex = new Texture2D(W, H, TextureFormat.RGBA32, false)
                {
                    name = "px_" + name,
                    filterMode = FilterMode.Point,
                    wrapMode = TextureWrapMode.Clamp,
                };
                tex.SetPixels32(_px);
                tex.Apply(false, false);
                return tex;
            }

            public Sprite ToSprite(string name, float ppu, Vector2 pivot)
            {
                var tex = ToTexture(name);
                var sprite = Sprite.Create(tex, new Rect(0, 0, W, H), pivot, ppu, 0, SpriteMeshType.FullRect);
                sprite.name = name;
                return sprite;
            }
        }
    }
}
