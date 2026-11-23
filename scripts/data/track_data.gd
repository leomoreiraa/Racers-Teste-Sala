@tool
class_name TrackData
extends Resource

## Recurso de configuração de pista para o projeto Racers.
## Salve arquivos .tres deste tipo em res://content/tracks/ para aparecerem automaticamente no Menu Principal!

@export_group("Identidade da Pista")
@export var track_id: String = "nova_pista"
@export var display_name: String = "NOVA PISTA"
@export_multiline var description: String = "CIRCUITO CUSTOMIZADO\nCRIADO NO RACERS STUDIO"
@export var accent_color: Color = Color(0.0, 0.94, 1.0, 1.0)
@export var sort_order: int = 10

@export_group("Cena & Regras")
@export_file("*.tscn") var scene_path: String = "res://scenes/game/game.tscn"
@export var preview_image: Texture2D
@export_range(1, 20, 1) var total_laps: int = 3
