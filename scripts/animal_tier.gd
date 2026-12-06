class_name AnimalTier
extends Resource
## Immutable-ish description of one merge tier.
##
## Keeping the progression in a Resource lets designers tune scores and
## spawning without touching GridLogic. GridLogic only ever asks this object
## for numbers, so it remains headless-testable.

@export var tier: int = 1
@export var display_name: String = "Bee"
@export var model_path: String = "res://assets/models/animal-bee.glb"
@export var fallback_color: Color = Color("#f6c945")
@export var base_score: int = 10
@export var spawn_weight: float = 0.0
