local target = require("agents.target")

rex.block_type({
	name = "com.junr03.agents",
	title = "Agents",
	draw = function(_, frame)
		frame:print(1, 1, rex.text.truncate(target.label, frame.width))
	end,
})
