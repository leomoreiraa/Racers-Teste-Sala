@tool
extends Control

@export var ticker_speed: float = 65.0
@export var ticker_text: String = "/// RADAR POLICIAL: ATIVIDADE INTENSA NO ANEL VIÁRIO SUL /// CORRIDAS ILEGAIS MARCADAS PARA 02:30 AM /// MOTOR TWIN-TURBO PRONTO /// SISTEMA NITROGEN CARREGADO A 100% /// RESPEITO SE CONQUISTA NA PISTA E NÃO NA CONVERSA /// ATENÇÃO: VIATURAS DESCARACTERIZADAS PATRULHANDO O SETOR INDUSTRIAL ///":
	set(v):
		ticker_text = v
		_calculate_text_size()

var scroll_pos: float = 0.0
var text_width: float = 2000.0

func _ready() -> void:
	custom_minimum_size = Vector2(0, 26)
	_calculate_text_size()

func _calculate_text_size() -> void:
	var font = ThemeDB.fallback_font
	text_width = font.get_string_size(ticker_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 80.0

func _process(delta: float) -> void:
	scroll_pos -= ticker_speed * delta
	if text_width > 0:
		if scroll_pos < -text_width:
			scroll_pos += text_width
	queue_redraw()

func _draw() -> void:
	# Dark background
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.05, 0.07, 0.95))
	
	# Top border neon line
	draw_line(Vector2(0, 0), Vector2(size.x, 0), Color(0.83, 1.0, 0.0, 0.6), 1.0)
	
	# Left badge `[RADIO SCANNER]`
	var badge_w = 110.0
	var badge_rect = Rect2(Vector2.ZERO, Vector2(badge_w, size.y))
	draw_rect(badge_rect, Color(0.83, 1.0, 0.0, 0.9))
	
	var font = ThemeDB.fallback_font
	draw_string(font, Vector2(10, 18), "SCANNER DE RUA", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.05, 0.05, 0.05, 1.0))
	
	# Draw scrolling text with clipping
	var clip_rect = Rect2(badge_w + 10.0, 0.0, size.x - badge_w - 10.0, size.y)
	
	var x = badge_w + 10.0 + scroll_pos
	while x < size.x:
		if x + text_width > badge_w + 10.0:
			draw_string(font, Vector2(x, 18), ticker_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.8, 0.85, 0.92, 0.85))
		x += text_width
