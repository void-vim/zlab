pub  const screen_w = 800;
pub  const screen_h = 600;

pub  const cols = 10;
pub  const rows = 6;
pub  const brick_w = 72;
pub  const brick_h = 24;
pub  const brick_gap = 6;
pub  const bricks_left = (screen_w - (cols * brick_w + (cols - 1) * brick_gap)) / 2;
pub  const bricks_top = 60;

pub  const paddle_w = 110;
pub  const paddle_h = 14;
pub  const paddle_y = screen_h - 10;
pub  const paddle_speed = 600.0; // pixels per second

pub  const ball_size = 12;
pub  const start_speed = 360.0;
pub  const max_speed = 700.0;
