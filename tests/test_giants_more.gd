extends "res://tests/test_giants.gd"
## The other half of those that fly or walk. Run: TEST=test_giants_more tools/battles.sh

func _which(n: int) -> bool: return n % 2 == 1
