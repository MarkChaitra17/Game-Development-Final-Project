package main

import "core:math"
import "core:math/rand"
import "core:strconv"
import "core:strings"
import rl "vendor:raylib"

SCREEN_W :: 1200
SCREEN_H :: 800

ASSET_DIR     :: "assets" // folder holding player.png, grass.png, zombie*.png, gun-shot.mp3, zombie-bite.mp3
CONFIG_PATH   :: "config.txt"
SPAWN_RADIUS  :: 700.0 // circle around screen centre, beyond the screen edges

// Which way the sprites point when drawn unrotated, in degrees:
// 0 = right, 90 = down, 180 = left, -90 = up. Change this if your PNGs face another way.
SPRITE_FACING_DEG :: -90

// Upgrade limits
MAX_SPEED         :: 300.0
SPEED_STEP        :: 10.0
MIN_FIRE_COOLDOWN :: 0.2
FIRE_STEP         :: 0.1
MAX_PLAYER_HEALTH :: 20
HEALTH_COST       :: 5

// Bullet size upgrade (2.0 -> 5.0 in steps of 0.2 = 15 upgrades)
START_BULLET_RADIUS :: 2.0
RADIUS_STEP         :: 0.2
MAX_BULLET_RADIUS   :: 5.0
RADIUS_MAX_UPGRADES :: 15

// Piercing bullets
PIERCE_PACK     :: 5  // bullets per purchase
PIERCE_COST     :: 7  // points per pack
PIERCE_MAX_AMMO :: 50 // cap on stored piercing bullets
PIERCE_MAX_HITS :: 4  // zombies a piercing bullet can pass through

// Nuke
NUKE_COST       :: 250
NUKE_FLASH_TIME :: 0.4

// Bullet damage (starts at 1, max 3)
MAX_BULLET_DAMAGE :: 3
DAMAGE_COST_START :: 15 // cost of the first damage upgrade
DAMAGE_COST_STEP  :: 6 // each further damage upgrade costs this much more

// Shield: blocks one bite, then recharges
SHIELD_COST           :: 20
SHIELD_START_COOLDOWN :: 30.0 // seconds to recharge after absorbing a bite
SHIELD_COOLDOWN_STEP  :: 5.0  // recharge time removed per upgrade
SHIELD_MIN_COOLDOWN   :: 5.0
SHIELD_RECHARGE_COST  :: 15   // cost of each recharge upgrade

// Waves
WAVE_KILLS         :: 20    // kills needed to finish a wave
WAVE_HEALTH        :: 3     // health gained per wave survived
WAVE_POINTS        :: 5     // bonus points for the first wave survived
WAVE_POINTS_STEP   :: 5     // the bonus grows by this much every wave
WAVE_SPEED_STEP    :: 10.0  // zombie speed gained per wave
MAX_ENEMY_SPEED    :: 260.0
WAVE_BANNER_TIME   :: 2.0   // seconds the "WAVE N" banner shows
SPAWN_STEP         :: 0.2   // spawn interval shrinks by this each wave
MIN_SPAWN_INTERVAL :: 0.4

// ---------- Zombie types ----------
Zombie_Kind :: enum {
	Normal,
	Wave2,
	Wave4,
	Wave6,
	Wave8,
	Boss1,
	Boss2,
}

Kind_Info :: struct {
	file:     cstring,
	health:   int, // 0 = use enemy_health from config.txt
	min_wave: int, // first wave this type can spawn in
	chance:   f32, // chance to spawn alongside the normal zombie each spawn tick
	scale:    f32, // size multiplier on zombie_size
}

KIND_INFO := [Zombie_Kind]Kind_Info{
	.Normal = {file = ASSET_DIR + "/zombie.png",      health = 0,  min_wave = 1, chance = 1.0, scale = 1.0},
	.Wave2  = {file = ASSET_DIR + "/zombiewave2.png", health = 2,  min_wave = 2, chance = 0.25, scale = 1.0},
	.Wave4  = {file = ASSET_DIR + "/zombiewave4.png", health = 3,  min_wave = 4, chance = 0.25, scale = 1.0},
	.Wave6  = {file = ASSET_DIR + "/zombiewave6.png", health = 4,  min_wave = 6, chance = 0.25, scale = 1.0},
	.Wave8  = {file = ASSET_DIR + "/zombiewave8.png", health = 5,  min_wave = 8, chance = 0.25, scale = 1.0},
	.Boss1  = {file = ASSET_DIR + "/zombieboss1.png", health = 8,  min_wave = 4, chance = 0.10, scale = 1.5},
	.Boss2  = {file = ASSET_DIR + "/zombieboss2.png", health = 12, min_wave = 6, chance = 0.10, scale = 1.5},
}

// ---------- Data loaded from config.txt ----------
Config :: struct {
	player_speed:   f32,
	turn_speed:     f32, // no longer used now that the mouse aims, kept so old config files still load
	player_health:  f32,
	enemy_speed:    f32,
	enemy_health:   f32, // health of the normal zombie
	bite_cooldown:  f32, // seconds a zombie stays frozen/red after biting
	spawn_interval: f32, // wave 1 spawn interval, shrinks each wave
	bullet_speed:   f32,
	fire_cooldown:  f32,
	player_size:    f32,
	zombie_size:    f32,
}

// Fallbacks if config.txt is missing or a key is absent
DEFAULT_CONFIG :: Config{
	player_speed   = 300,
	turn_speed     = 180,
	player_health  = 10,
	enemy_speed    = 90,
	enemy_health   = 2,
	bite_cooldown  = 1.0,
	spawn_interval = 1.0,
	bullet_speed   = 700,
	fire_cooldown  = 0.25,
	player_size    = 48,
	zombie_size    = 48,
}

load_config :: proc(path: cstring) -> Config {
	cfg := DEFAULT_CONFIG

	text := rl.LoadFileText(path)
	if text == nil {
		rl.TraceLog(.WARNING, "config.txt not found, using defaults")
		return cfg
	}
	defer rl.UnloadFileText(text)

	rest := string(cstring(text))
	for line in strings.split_lines_iterator(&rest) {
		trimmed := strings.trim_space(line)
		if len(trimmed) == 0 || trimmed[0] == '#' { continue }

		fields := strings.fields(trimmed, context.temp_allocator)
		if len(fields) < 2 { continue }

		v, ok := strconv.parse_f32(fields[1])
		if !ok { continue }

		switch fields[0] {
		case "player_speed":   cfg.player_speed   = v
		case "turn_speed":     cfg.turn_speed     = v
		case "player_health":  cfg.player_health  = v
		case "enemy_speed":    cfg.enemy_speed    = v
		case "enemy_health":   cfg.enemy_health   = v
		case "bite_cooldown":  cfg.bite_cooldown  = v
		case "spawn_interval": cfg.spawn_interval = v
		case "bullet_speed":   cfg.bullet_speed   = v
		case "fire_cooldown":  cfg.fire_cooldown  = v
		case "player_size":    cfg.player_size    = v
		case "zombie_size":    cfg.zombie_size    = v
		}
	}
	free_all(context.temp_allocator)
	return cfg
}

// ---------- Assets: loaded once, shared ----------
Assets :: struct {
	player:     rl.Texture2D,
	background: rl.Texture2D,
	zombies:    [Zombie_Kind]rl.Texture2D,
	gunshot:    rl.Sound,
	bite:       rl.Sound,
}

load_texture_keyed :: proc(path: cstring, key: rl.Color) -> rl.Texture2D {
	img := rl.LoadImage(path)
	defer rl.UnloadImage(img)
	rl.ImageColorReplace(&img, key, {0, 0, 0, 0})
	return rl.LoadTextureFromImage(img)
}

load_assets :: proc() -> Assets {
	a := Assets{
		player     = load_texture_keyed(ASSET_DIR + "/player.png", {255, 0, 255, 255}),
		background = rl.LoadTexture(ASSET_DIR + "/grass.png"),
		gunshot    = rl.LoadSound(ASSET_DIR + "/gun-shot.mp3"),
		bite       = rl.LoadSound(ASSET_DIR + "/zombie-bite.mp3"),
	}
	rl.SetTextureFilter(a.background, .POINT) // keep the pixel art crisp when scaled up
	for kind in Zombie_Kind {
		a.zombies[kind] = load_texture_keyed(KIND_INFO[kind].file, {255, 0, 255, 255})
	}
	return a
}

unload_assets :: proc(a: ^Assets) {
	rl.UnloadTexture(a.player)
	rl.UnloadTexture(a.background)
	for t in a.zombies {
		rl.UnloadTexture(t)
	}
	rl.UnloadSound(a.gunshot)
	rl.UnloadSound(a.bite)
}

// ---------- Game types ----------
Player :: struct {
	x, y:  f32, // top-left
	w, h:  f32,
	speed: f32,
	angle: f32, // facing, in degrees (0 = right, 90 = down), follows the mouse
}

Bullet :: struct {
	pos, vel:  rl.Vector2,
	piercing:  bool,
	hit_ids:   [PIERCE_MAX_HITS]int, // zombies this piercing bullet already damaged
	hit_count: int,
}

Enemy :: struct {
	id:         int,
	kind:       Zombie_Kind,
	x, y:       f32, // centre
	w, h:       f32,
	speed:      f32,
	angle:      f32, // facing, in degrees
	health:     int,
	bite_timer: f32, // seconds until this zombie can move/bite again
}

Game_State :: enum {
	Menu,
	Playing,
	Upgrades,
}

Game :: struct {
	state:           Game_State,
	player:          Player,
	player_health:   int,
	bullets:         [dynamic]Bullet,
	enemies:         [dynamic]Enemy,
	next_enemy_id:   int,
	spawn_timer:     f32,
	fire_timer:      f32,
	fire_cooldown:   f32, // current value, changed by upgrades
	bullet_radius:   f32, // current value, changed by upgrades
	bullet_damage:   int, // current value, changed by upgrades
	enemy_speed:     f32, // current zombie speed, rises each wave
	wave:            int,
	wave_points:     int, // bonus points for the next wave survived, grows each wave
	wave_banner:     f32, // seconds left on the "WAVE N" banner
	kills:           int,
	points:          int,
	speed_upgrades:  int,
	fire_upgrades:   int,
	radius_upgrades: int,
	pierce_ammo:     int,
	pierce_on:       bool,
	nuke_bought:     bool,
	nuke_ready:      bool,
	flash:           f32, // white screen flash timer after a nuke
	shield_owned:    bool,
	shield_ready:    bool, // true = shield is up and will block the next bite
	shield_timer:    f32,  // seconds until a spent shield comes back
	shield_cooldown: f32,  // current recharge time, shortened by upgrades
	cfg:             Config,
	assets:          Assets,
}

// Unit vector for an angle in degrees
facing :: proc(angle_deg: f32) -> rl.Vector2 {
	r := angle_deg * math.RAD_PER_DEG
	return {math.cos(r), math.sin(r)}
}

player_center :: proc(p: Player) -> rl.Vector2 {
	return {p.x + p.w / 2, p.y + p.h / 2}
}

// Zombie speed for a given wave: base + 10 per wave survived, capped at 260
enemy_speed_for_wave :: proc(g: ^Game, wave: int) -> f32 {
	s := g.cfg.enemy_speed + WAVE_SPEED_STEP * f32(wave - 1)
	return min(s, MAX_ENEMY_SPEED)
}

// Spawn interval for a given wave: config value, minus 0.2 per wave, floor of 0.4
spawn_interval_for_wave :: proc(g: ^Game, wave: int) -> f32 {
	s := g.cfg.spawn_interval - SPAWN_STEP * f32(wave - 1)
	return max(s, MIN_SPAWN_INTERVAL)
}

reset_game :: proc(g: ^Game) {
	s := g.cfg.player_size
	g.player = Player{
		x = SCREEN_W / 2 - s / 2,
		y = SCREEN_H / 2 - s / 2,
		w = s,
		h = s,
		speed = g.cfg.player_speed,
		angle = -90, // start facing up (the mouse takes over right away)
	}
	g.player_health = int(g.cfg.player_health)
	clear(&g.bullets)
	clear(&g.enemies)
	g.next_enemy_id = 0
	g.spawn_timer = 0
	g.fire_timer = 0
	g.kills = 0
	g.points = 0
	g.speed_upgrades = 0
	g.fire_upgrades = 0
	g.radius_upgrades = 0
	g.fire_cooldown = g.cfg.fire_cooldown
	g.bullet_radius = START_BULLET_RADIUS
	g.bullet_damage = 1
	g.pierce_ammo = 0
	g.pierce_on = false
	g.nuke_bought = false
	g.nuke_ready = false
	g.flash = 0
	g.shield_owned = false
	g.shield_ready = false
	g.shield_timer = 0
	g.shield_cooldown = SHIELD_START_COOLDOWN
	g.wave = 1
	g.wave_points = WAVE_POINTS
	g.enemy_speed = enemy_speed_for_wave(g, 1)
	g.wave_banner = WAVE_BANNER_TIME
}

// Spawn one zombie of the given kind on a big circle around the screen
spawn_enemy :: proc(g: ^Game, kind: Zombie_Kind) {
	info := KIND_INFO[kind]
	angle := rand.float32() * 2 * math.PI
	s := g.cfg.zombie_size * info.scale

	health := info.health
	if kind == .Normal { health = int(g.cfg.enemy_health) }

	append(&g.enemies, Enemy{
		id     = g.next_enemy_id,
		kind   = kind,
		x      = SCREEN_W / 2 + math.cos(angle) * SPAWN_RADIUS,
		y      = SCREEN_H / 2 + math.sin(angle) * SPAWN_RADIUS,
		w      = s,
		h      = s,
		speed  = g.enemy_speed,
		angle  = angle * math.DEG_PER_RAD + 180, // initially looking toward the centre
		health = health,
	})
	g.next_enemy_id += 1
}

// One spawn tick: the normal zombie always spawns, and every other
// unlocked type rolls its own chance to spawn alongside it
spawn_zombies :: proc(g: ^Game) {
	spawn_enemy(g, .Normal)

	for kind in Zombie_Kind {
		if kind == .Normal { continue }
		info := KIND_INFO[kind]
		if g.wave >= info.min_wave && rand.float32() < info.chance {
			spawn_enemy(g, kind)
		}
	}
}

already_hit :: proc(b: ^Bullet, id: int) -> bool {
	for k in 0 ..< b.hit_count {
		if b.hit_ids[k] == id { return true }
	}
	return false
}

// Every WAVE_KILLS kills starts a new wave.
// A while loop in case a nuke clears enough zombies to skip past several waves.
// The bonus points grow every wave: 5, 10, 15, 20, ...
check_wave :: proc(g: ^Game) {
	for g.kills >= g.wave * WAVE_KILLS {
		g.wave += 1
		g.player_health += WAVE_HEALTH
		g.points += g.wave_points
		g.wave_points += WAVE_POINTS_STEP
		g.enemy_speed = enemy_speed_for_wave(g, g.wave)
		g.wave_banner = WAVE_BANNER_TIME

		// zombies already on screen speed up too
		for &e in g.enemies {
			e.speed = g.enemy_speed
		}
	}
}

// ---------- Upgrades ----------
speed_maxed    :: proc(g: ^Game) -> bool { return g.player.speed >= MAX_SPEED }
fire_maxed     :: proc(g: ^Game) -> bool { return g.fire_cooldown <= MIN_FIRE_COOLDOWN + 0.001 }
health_maxed   :: proc(g: ^Game) -> bool { return g.player_health >= MAX_PLAYER_HEALTH }
radius_maxed   :: proc(g: ^Game) -> bool { return g.radius_upgrades >= RADIUS_MAX_UPGRADES }
pierce_maxed   :: proc(g: ^Game) -> bool { return g.pierce_ammo + PIERCE_PACK > PIERCE_MAX_AMMO }
damage_maxed   :: proc(g: ^Game) -> bool { return g.bullet_damage >= MAX_BULLET_DAMAGE }
recharge_maxed :: proc(g: ^Game) -> bool { return g.shield_cooldown <= SHIELD_MIN_COOLDOWN + 0.001 }

// Costs rise with each purchase (health, piercing, nuke, shield and recharge are flat)
speed_cost  :: proc(g: ^Game) -> int { return 3 + 2 * g.speed_upgrades }
fire_cost   :: proc(g: ^Game) -> int { return 1 + g.fire_upgrades }
health_cost :: proc(g: ^Game) -> int { return HEALTH_COST }
radius_cost :: proc(g: ^Game) -> int { return 3 + g.radius_upgrades }
damage_cost :: proc(g: ^Game) -> int { return DAMAGE_COST_START + DAMAGE_COST_STEP * (g.bullet_damage - 1) }

// Pass 1: logic only, no drawing
update :: proc(g: ^Game, dt: f32) {
	switch g.state {
	case .Menu:
		if rl.IsKeyPressed(.ENTER) {
			reset_game(g)
			g.state = .Playing
		}

	case .Playing:
		p := &g.player

		// WASD moves the player up / left / down / right on the screen,
		// no matter which way they are facing
		move := rl.Vector2{0, 0}
		if rl.IsKeyDown(.W) { move.y -= 1 }
		if rl.IsKeyDown(.S) { move.y += 1 }
		if rl.IsKeyDown(.A) { move.x -= 1 }
		if rl.IsKeyDown(.D) { move.x += 1 }

		if move.x != 0 || move.y != 0 {
			// normalise so moving diagonally isn't faster
			length := math.sqrt(move.x * move.x + move.y * move.y)
			move /= length
			p.x += move.x * p.speed * dt
			p.y += move.y * p.speed * dt
		}

		// keep player on screen
		p.x = clamp(p.x, 0, SCREEN_W - p.w)
		p.y = clamp(p.y, 0, SCREEN_H - p.h)

		pc := player_center(p^)

		// the player always faces the mouse
		mouse := rl.GetMousePosition()
		p.angle = math.atan2(mouse.y - pc.y, mouse.x - pc.x) * math.DEG_PER_RAD
		fwd := facing(p.angle)

		// B toggles piercing bullets (only if you have some)
		if rl.IsKeyPressed(.B) && g.pierce_ammo > 0 {
			g.pierce_on = !g.pierce_on
		}

		// N detonates the nuke if you bought it: kills every zombie
		if rl.IsKeyPressed(.N) && g.nuke_ready {
			n := len(g.enemies)
			g.kills += n
			g.points += n
			clear(&g.enemies)
			g.nuke_ready = false
			g.flash = NUKE_FLASH_TIME
		}
		if g.flash > 0 { g.flash -= dt }
		if g.wave_banner > 0 { g.wave_banner -= dt }

		// a spent shield counts down, then comes back
		if g.shield_owned && !g.shield_ready {
			g.shield_timer -= dt
			if g.shield_timer <= 0 {
				g.shield_ready = true
			}
		}

		// holding the left mouse button shoots toward the mouse
		g.fire_timer -= dt
		if rl.IsMouseButtonDown(.LEFT) && g.fire_timer <= 0 {
			muzzle := pc + fwd * (p.w / 2)
			use_pierce := g.pierce_on && g.pierce_ammo > 0
			append(&g.bullets, Bullet{
				pos      = muzzle,
				vel      = fwd * g.cfg.bullet_speed,
				piercing = use_pierce,
			})
			if use_pierce {
				g.pierce_ammo -= 1
				if g.pierce_ammo <= 0 { g.pierce_on = false }
			}
			rl.PlaySound(g.assets.gunshot)
			g.fire_timer = g.fire_cooldown
		}

		// spawning: interval shrinks every wave
		g.spawn_timer += dt
		if g.spawn_timer >= spawn_interval_for_wave(g, g.wave) {
			g.spawn_timer = 0
			spawn_zombies(g)
		}

		// bullets move, remove when off-screen
		for i := len(g.bullets) - 1; i >= 0; i -= 1 {
			b := &g.bullets[i]
			b.pos += b.vel * dt
			if b.pos.x < 0 || b.pos.x > SCREEN_W || b.pos.y < 0 || b.pos.y > SCREEN_H {
				unordered_remove(&g.bullets, i)
			}
		}

		// enemies turn to face the player, then walk the way they face
		// (a zombie that just bit stands still until its cooldown is over)
		for &e in g.enemies {
			e.bite_timer -= dt

			dx := pc.x - e.x
			dy := pc.y - e.y
			e.angle = math.atan2(dy, dx) * math.DEG_PER_RAD

			if e.bite_timer <= 0 {
				dir := facing(e.angle)
				e.x += dir.x * e.speed * dt
				e.y += dir.y * e.speed * dt
			}
		}

		// bullet vs enemy
		for i := len(g.bullets) - 1; i >= 0; i -= 1 {
			for j := len(g.enemies) - 1; j >= 0; j -= 1 {
				b := &g.bullets[i]
				e := &g.enemies[j]

				// a piercing bullet only damages each zombie once
				if b.piercing && already_hit(b, e.id) { continue }

				dx := b.pos.x - e.x
				dy := b.pos.y - e.y
				r := e.w / 2 + g.bullet_radius
				if dx * dx + dy * dy < r * r {
					e.health -= g.bullet_damage

					if b.piercing && b.hit_count < len(b.hit_ids) {
						b.hit_ids[b.hit_count] = e.id
						b.hit_count += 1
					}

					if e.health <= 0 {
						unordered_remove(&g.enemies, j)
						g.kills += 1
						g.points += 1
					}

					// normal bullets stop at the first zombie;
					// piercing ones stop after PIERCE_MAX_HITS zombies
					if !b.piercing || b.hit_count >= PIERCE_MAX_HITS {
						unordered_remove(&g.bullets, i)
						break
					}
				}
			}
		}

		// kills from the nuke and from bullets are both counted by now
		check_wave(g)

		// zombies bite the player on contact, each with its own cooldown
		for &e in g.enemies {
			dx := pc.x - e.x
			dy := pc.y - e.y
			r := (p.w + e.w) / 4 // slightly forgiving hitbox
			if dx * dx + dy * dy < r * r && e.bite_timer <= 0 {
				e.bite_timer = g.cfg.bite_cooldown

				if g.shield_ready {
					// shield soaks this bite, then starts recharging
					g.shield_ready = false
					g.shield_timer = g.shield_cooldown
				} else {
					g.player_health -= 1
					rl.PlaySound(g.assets.bite)

					if g.player_health <= 0 {
						g.state = .Menu
						break
					}
				}
			}
		}

		if rl.IsKeyPressed(.P) {
			g.state = .Upgrades
		}

		if rl.IsKeyPressed(.ESCAPE) {
			g.state = .Menu
		}

	case .Upgrades:
		// game is paused: nothing else updates while this menu is open
		if rl.IsKeyPressed(.P) || rl.IsKeyPressed(.ESCAPE) {
			g.state = .Playing
		}

		// 1: speed
		if rl.IsKeyPressed(.ONE) && !speed_maxed(g) && g.points >= speed_cost(g) {
			g.points -= speed_cost(g)
			g.speed_upgrades += 1
			g.player.speed = min(g.cfg.player_speed + SPEED_STEP * f32(g.speed_upgrades), MAX_SPEED)
		}

		// 2: health
		if rl.IsKeyPressed(.TWO) && !health_maxed(g) && g.points >= health_cost(g) {
			g.points -= health_cost(g)
			g.player_health += 1
		}

		// 3: fire cooldown
		if rl.IsKeyPressed(.THREE) && !fire_maxed(g) && g.points >= fire_cost(g) {
			g.points -= fire_cost(g)
			g.fire_upgrades += 1
			g.fire_cooldown = max(g.cfg.fire_cooldown - FIRE_STEP * f32(g.fire_upgrades), MIN_FIRE_COOLDOWN)
		}

		// 4: bullet size
		if rl.IsKeyPressed(.FOUR) && !radius_maxed(g) && g.points >= radius_cost(g) {
			g.points -= radius_cost(g)
			g.radius_upgrades += 1
			g.bullet_radius = min(START_BULLET_RADIUS + RADIUS_STEP * f32(g.radius_upgrades), MAX_BULLET_RADIUS)
		}

		// 5: piercing pack
		if rl.IsKeyPressed(.FIVE) && !pierce_maxed(g) && g.points >= PIERCE_COST {
			g.points -= PIERCE_COST
			g.pierce_ammo += PIERCE_PACK
		}

		// 6: nuke (once per run)
		if rl.IsKeyPressed(.SIX) && !g.nuke_bought && g.points >= NUKE_COST {
			g.points -= NUKE_COST
			g.nuke_bought = true
			g.nuke_ready = true
		}

		// 7: bullet damage
		if rl.IsKeyPressed(.SEVEN) && !damage_maxed(g) && g.points >= damage_cost(g) {
			g.points -= damage_cost(g)
			g.bullet_damage += 1
		}

		// 8: shield (once per run, comes with the first one ready)
		if rl.IsKeyPressed(.EIGHT) && !g.shield_owned && g.points >= SHIELD_COST {
			g.points -= SHIELD_COST
			g.shield_owned = true
			g.shield_ready = true
		}

		// 9: shield recharge time (needs the shield first)
		if rl.IsKeyPressed(.NINE) && g.shield_owned && !recharge_maxed(g) && g.points >= SHIELD_RECHARGE_COST {
			g.points -= SHIELD_RECHARGE_COST
			g.shield_cooldown = max(g.shield_cooldown - SHIELD_COOLDOWN_STEP, SHIELD_MIN_COOLDOWN)
			// if the shield is mid-recharge, don't make it wait longer than the new time
			g.shield_timer = min(g.shield_timer, g.shield_cooldown)
		}
	}
}

draw_sprite :: proc(tex: rl.Texture2D, cx, cy, w, h, angle_deg: f32, tint: rl.Color) {
	src := rl.Rectangle{0, 0, f32(tex.width), f32(tex.height)}
	dst := rl.Rectangle{cx, cy, w, h}
	// origin at the sprite centre so it spins in place
	rl.DrawTexturePro(tex, src, dst, {w / 2, h / 2}, angle_deg - SPRITE_FACING_DEG, tint)
}

// Draw the background cropped to the screen's shape, centred, so it isn't stretched
draw_background :: proc(tex: rl.Texture2D) {
	tw := f32(tex.width)
	th := f32(tex.height)

	crop_w := tw
	crop_h := tw * f32(SCREEN_H) / f32(SCREEN_W)
	if crop_h > th {
		crop_h = th
		crop_w = th * f32(SCREEN_W) / f32(SCREEN_H)
	}

	src := rl.Rectangle{(tw - crop_w) / 2, (th - crop_h) / 2, crop_w, crop_h}
	dst := rl.Rectangle{0, 0, SCREEN_W, SCREEN_H}
	rl.DrawTexturePro(tex, src, dst, {0, 0}, 0, rl.WHITE)
}

upgrade_color :: proc(maxed, affordable: bool) -> rl.Color {
	if maxed { return rl.GRAY }
	if affordable { return rl.WHITE }
	return {200, 80, 80, 255}
}

draw_centered :: proc(text: cstring, y, size: i32, color: rl.Color) {
	w := rl.MeasureText(text, size)
	rl.DrawText(text, SCREEN_W / 2 - w / 2, y, size, color)
}

// Pass 2: reads data and draws, changes nothing
render :: proc(g: ^Game) {
	rl.BeginDrawing()
	defer rl.EndDrawing()
	rl.ClearBackground({63, 155, 11, 255})
	draw_background(g.assets.background)

	switch g.state {
	case .Menu:
		title :: "SHOOTER"
		prompt :: "Press ENTER to start"
		controls :: "WASD move   Mouse aim   Left click shoot   P upgrades   B piercing   N nuke"

		title_w := rl.MeasureText(title, 50)
		prompt_w := rl.MeasureText(prompt, 24)
		controls_w := rl.MeasureText(controls, 20)

		rl.DrawText(title, SCREEN_W / 2 - title_w / 2, SCREEN_H / 2 - 60, 50, rl.WHITE)
		rl.DrawText(prompt, SCREEN_W / 2 - prompt_w / 2, SCREEN_H / 2 + 10, 24, rl.WHITE)
		rl.DrawText(controls, SCREEN_W / 2 - controls_w / 2, SCREEN_H / 2 + 50, 20, rl.WHITE)

	case .Playing, .Upgrades:
		for e in g.enemies {
			tint := rl.WHITE
			if e.bite_timer > 0 { tint = rl.RED } // biting / cooling down
			draw_sprite(g.assets.zombies[e.kind], e.x, e.y, e.w, e.h, e.angle, tint)
		}

		for b in g.bullets {
			col := rl.YELLOW
			if b.piercing { col = rl.ORANGE }
			rl.DrawCircleV(b.pos, g.bullet_radius, col)
		}

		p := g.player
		pc := player_center(p)
		draw_sprite(g.assets.player, pc.x, pc.y, p.w, p.h, p.angle, rl.WHITE)

		// shield ring around the player while the shield is up
		if g.shield_ready {
			rl.DrawCircleLines(i32(pc.x), i32(pc.y), p.w * 0.8, rl.SKYBLUE)
			rl.DrawCircleLines(i32(pc.x), i32(pc.y), p.w * 0.8 + 1, rl.SKYBLUE)
		}

		rl.DrawText(rl.TextFormat("Kills: %d", i32(g.kills)), 10, 10, 24, rl.WHITE)
		rl.DrawText(rl.TextFormat("Health: %d", i32(g.player_health)), 10, 40, 24, rl.RED)
		rl.DrawText(rl.TextFormat("Points: %d", i32(g.points)), 10, 70, 24, rl.YELLOW)
		rl.DrawText("P: upgrades", 10, 100, 20, rl.WHITE)

		if g.pierce_ammo > 0 {
			if g.pierce_on {
				rl.DrawText(rl.TextFormat("Piercing [B]: ON (%d left)", i32(g.pierce_ammo)), 10, 130, 20, rl.ORANGE)
			} else {
				rl.DrawText(rl.TextFormat("Piercing [B]: OFF (%d left)", i32(g.pierce_ammo)), 10, 130, 20, rl.WHITE)
			}
		}
		if g.nuke_ready {
			rl.DrawText("NUKE READY [N]", 10, 160, 20, rl.ORANGE)
		}
		if g.shield_owned {
			if g.shield_ready {
				rl.DrawText("Shield: READY", 10, 190, 20, rl.SKYBLUE)
			} else {
				rl.DrawText(rl.TextFormat("Shield: recharging %.0fs", f64(g.shield_timer)), 10, 190, 20, rl.GRAY)
			}
		}

		// wave info, top right
		wave_text := rl.TextFormat("Wave %d", i32(g.wave))
		wave_w := rl.MeasureText(wave_text, 28)
		rl.DrawText(wave_text, SCREEN_W - wave_w - 10, 10, 28, rl.WHITE)

		progress := rl.TextFormat("%d / %d kills", i32(g.kills), i32(g.wave * WAVE_KILLS))
		progress_w := rl.MeasureText(progress, 20)
		rl.DrawText(progress, SCREEN_W - progress_w - 10, 44, 20, rl.WHITE)

		// wave banner (fades out)
		if g.wave_banner > 0 {
			a := u8(clamp(g.wave_banner / WAVE_BANNER_TIME, 0, 1) * 255)
			draw_centered(rl.TextFormat("WAVE %d", i32(g.wave)), 90, 60, {255, 255, 255, a})
		}

		// nuke flash
		if g.flash > 0 {
			a := u8(clamp(g.flash / NUKE_FLASH_TIME, 0, 1) * 220)
			rl.DrawRectangle(0, 0, SCREEN_W, SCREEN_H, {255, 255, 255, a})
		}

		if g.state == .Upgrades {
			rl.DrawRectangle(0, 0, SCREEN_W, SCREEN_H, {0, 0, 0, 180})

			draw_centered("UPGRADES", 130, 50, rl.WHITE)
			draw_centered(rl.TextFormat("Points: %d", i32(g.points)), 200, 30, rl.YELLOW)

			// 1: speed
			c1 := speed_cost(g)
			col1 := upgrade_color(speed_maxed(g), g.points >= c1)
			if speed_maxed(g) {
				draw_centered(rl.TextFormat("[1] Speed: %.0f (MAX)", f64(g.player.speed)), 280, 26, col1)
			} else {
				next := min(g.player.speed + SPEED_STEP, MAX_SPEED)
				draw_centered(rl.TextFormat("[1] Speed: %.0f -> %.0f   Cost: %d", f64(g.player.speed), f64(next), i32(c1)), 280, 26, col1)
			}

			// 2: health
			c2 := health_cost(g)
			col2 := upgrade_color(health_maxed(g), g.points >= c2)
			if health_maxed(g) {
				draw_centered(rl.TextFormat("[2] Health: %d (MAX)", i32(g.player_health)), 330, 26, col2)
			} else {
				draw_centered(rl.TextFormat("[2] Health: %d -> %d   Cost: %d", i32(g.player_health), i32(g.player_health + 1), i32(c2)), 330, 26, col2)
			}

			// 3: fire rate
			c3 := fire_cost(g)
			col3 := upgrade_color(fire_maxed(g), g.points >= c3)
			if fire_maxed(g) {
				draw_centered(rl.TextFormat("[3] Fire cooldown: %.1fs (MAX)", f64(g.fire_cooldown)), 380, 26, col3)
			} else {
				next := max(g.fire_cooldown - FIRE_STEP, MIN_FIRE_COOLDOWN)
				draw_centered(rl.TextFormat("[3] Fire cooldown: %.1fs -> %.1fs   Cost: %d", f64(g.fire_cooldown), f64(next), i32(c3)), 380, 26, col3)
			}

			// 4: bullet size
			c4 := radius_cost(g)
			col4 := upgrade_color(radius_maxed(g), g.points >= c4)
			if radius_maxed(g) {
				draw_centered(rl.TextFormat("[4] Bullet size: %.1f (MAX)", f64(g.bullet_radius)), 430, 26, col4)
			} else {
				next := min(g.bullet_radius + RADIUS_STEP, MAX_BULLET_RADIUS)
				draw_centered(rl.TextFormat("[4] Bullet size: %.1f -> %.1f   Cost: %d", f64(g.bullet_radius), f64(next), i32(c4)), 430, 26, col4)
			}

			// 5: piercing pack
			col5 := upgrade_color(pierce_maxed(g), g.points >= PIERCE_COST)
			if pierce_maxed(g) {
				draw_centered(rl.TextFormat("[5] Piercing bullets: %d (MAX)", i32(g.pierce_ammo)), 480, 26, col5)
			} else {
				draw_centered(rl.TextFormat("[5] Piercing pack +%d   Have: %d   Cost: %d", i32(PIERCE_PACK), i32(g.pierce_ammo), i32(PIERCE_COST)), 480, 26, col5)
			}

			// 6: nuke
			if g.nuke_ready {
				draw_centered("[6] Nuke: OWNED (press N in game)", 530, 26, rl.GRAY)
			} else if g.nuke_bought {
				draw_centered("[6] Nuke: USED", 530, 26, rl.GRAY)
			} else {
				col6 := upgrade_color(false, g.points >= NUKE_COST)
				draw_centered(rl.TextFormat("[6] Nuke (one use)   Cost: %d", i32(NUKE_COST)), 530, 26, col6)
			}

			// 7: bullet damage
			c7 := damage_cost(g)
			col7 := upgrade_color(damage_maxed(g), g.points >= c7)
			if damage_maxed(g) {
				draw_centered(rl.TextFormat("[7] Bullet damage: %d (MAX)", i32(g.bullet_damage)), 580, 26, col7)
			} else {
				draw_centered(rl.TextFormat("[7] Bullet damage: %d -> %d   Cost: %d", i32(g.bullet_damage), i32(g.bullet_damage + 1), i32(c7)), 580, 26, col7)
			}

			// 8: shield
			if g.shield_owned {
				draw_centered("[8] Shield: OWNED", 630, 26, rl.GRAY)
			} else {
				col8 := upgrade_color(false, g.points >= SHIELD_COST)
				draw_centered(rl.TextFormat("[8] Shield (blocks 1 bite, %.0fs recharge)   Cost: %d", f64(g.shield_cooldown), i32(SHIELD_COST)), 630, 26, col8)
			}

			// 9: shield recharge time
			if !g.shield_owned {
				draw_centered("[9] Shield recharge: buy the shield first", 680, 26, rl.GRAY)
			} else if recharge_maxed(g) {
				draw_centered(rl.TextFormat("[9] Shield recharge: %.0fs (MAX)", f64(g.shield_cooldown)), 680, 26, rl.GRAY)
			} else {
				col9 := upgrade_color(false, g.points >= SHIELD_RECHARGE_COST)
				next := max(g.shield_cooldown - SHIELD_COOLDOWN_STEP, SHIELD_MIN_COOLDOWN)
				draw_centered(rl.TextFormat("[9] Shield recharge: %.0fs -> %.0fs   Cost: %d", f64(g.shield_cooldown), f64(next), i32(SHIELD_RECHARGE_COST)), 680, 26, col9)
			}

			draw_centered("P to resume", 740, 22, rl.WHITE)
		}
	}
}

main :: proc() {
	rl.InitWindow(SCREEN_W, SCREEN_H, "Shooter")
	defer rl.CloseWindow()
	rl.InitAudioDevice()
	defer rl.CloseAudioDevice()
	rl.SetTargetFPS(60)

	// Everything is loaded ONCE here, before the game loop
	game := Game{
		state  = .Menu,
		cfg    = load_config(CONFIG_PATH),
		assets = load_assets(),
	}
	defer unload_assets(&game.assets)
	defer delete(game.bullets)
	defer delete(game.enemies)

	reset_game(&game)

	for !rl.WindowShouldClose() {
		update(&game, rl.GetFrameTime())
		render(&game)
	}
}