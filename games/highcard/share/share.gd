extends RefCounted

## Shares this game: opens the phone's share sheet with the game's title and
## its plain link (no ?v=, ?room= or &p=), or copies the link.
## Master copy: template/share/share.gd. Every game has a copy at share/share.gd.
##
##   const Share = preload("res://share/share.gd")
##   Share.attach(my_button)                 # title = config/name
##   Share.attach(my_button, "High Card")    # or a nicer title
##
## Put a Share button on the first screen/menu of every game.


## Makes a button share the game. While the link is shown as copied, the
## button reads "Link copied" for two seconds.
static func attach(button: Button, title := "") -> void:
	button.pressed.connect(func() -> void:
		if share_game(title) != "copied":
			return
		if button.text != "Link copied":
			button.set_meta("share_text", button.text)
		button.text = "Link copied"
		await button.get_tree().create_timer(2.0).timeout
		if is_instance_valid(button) and button.text == "Link copied":
			button.text = str(button.get_meta("share_text", "Share")))


## Opens the share sheet, or copies the link. Returns "shared", "copied" or "".
static func share_game(title := "") -> String:
	if title == "":
		title = str(ProjectSettings.get_setting("application/config/name"))
	var link := game_link()
	if OS.has_feature("web"):
		var how = JavaScriptBridge.eval("""(function(t, l){
			if (navigator.share) { navigator.share({title: t, text: t, url: l}).catch(function(){}); return 'shared'; }
			if (navigator.clipboard) { navigator.clipboard.writeText(l); return 'copied'; }
			return '';
		})(%s, %s)""" % [JSON.stringify(title), JSON.stringify(link)])
		return "" if how == null else str(how)
	DisplayServer.clipboard_set(link)
	return "copied"


## The game's address without any query or #fragment.
static func game_link() -> String:
	if OS.has_feature("web"):
		var l = JavaScriptBridge.eval("location.origin + location.pathname")
		if l != null:
			return str(l)
	return "(game link - only available in the web build)"
