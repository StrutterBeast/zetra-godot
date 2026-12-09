class_name GogoMenu
extends Resource
## A page of controls. Save these as .tres files to build your own menus,
## or use make_default() for the standard Gogo Loco layout.

@export var title := ""
@export var items: Array[GogoMenuItem] = []


static func make_default() -> GogoMenu:
	var tuning := GogoMenu.new()
	tuning.title = "Tuning"
	tuning.items.append(GogoMenuItem.make_radial("Walk speed", GogoLoco.P_SPEED, 0.25, 2.0))
	tuning.items.append(GogoMenuItem.make_radial("Jump height", GogoLoco.P_JUMP, 0.0, 3.0))
	tuning.items.append(GogoMenuItem.make_radial("Fly speed", GogoLoco.P_FLY_SPEED, 0.25, 3.0))
	tuning.items.append(GogoMenuItem.make_radial("View height", GogoLoco.P_VIEW_HEIGHT, -0.5, 0.5))

	var root := GogoMenu.new()
	root.title = "Gogo Loco"
	root.items.append(GogoMenuItem.make_toggle("Crouch", GogoLoco.P_STANCE, GogoLoco.Stance.CROUCH))
	root.items.append(GogoMenuItem.make_toggle("Prone", GogoLoco.P_STANCE, GogoLoco.Stance.PRONE))
	root.items.append(GogoMenuItem.make_toggle("Sit", GogoLoco.P_STANCE, GogoLoco.Stance.SIT))
	root.items.append(GogoMenuItem.make_toggle("Fly", GogoLoco.P_FLYING))
	root.items.append(GogoMenuItem.make_toggle("Lock movement", GogoLoco.P_LOCKED))
	root.items.append(GogoMenuItem.make_submenu("Tuning", tuning))
	return root
