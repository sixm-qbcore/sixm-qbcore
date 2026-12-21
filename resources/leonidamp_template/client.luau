local function showTotal()
    local text, problem = LM.events.callback("count")
    if not text then text = "No answer: " .. tostring(problem) end
    LM.events.notify(text)
end
register_command("flyercount", function()
    LM.events.thread(showTotal)
end, {help="How many flyers were taken"})
