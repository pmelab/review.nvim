local M = {}

M.defaults = {
	keys = {
		start = { lhs = "<leader>rs", desc = "Start review" },
		check = { lhs = "<leader>rc", desc = "Check file" },
		unchecked = { lhs = "<leader>ru", desc = "Pick unchecked" },
		finish = { lhs = "<leader>rf", desc = "Finish review" },
		open_diff = { lhs = "gd", desc = "Open file diff" },
	},
}

M.config = {}

local function get_git_icon()
	local ok, mini_icons = pcall(require, "mini.icons")
	if ok then
		local icon, hl = mini_icons.get("filetype", "git")
		return { icon = icon, hl = hl }
	end
	return nil
end

-- Helper to run git commands asynchronously with safety flags
local function git_command(args, callback)
	local cmd =
		vim.list_extend({ "git", "--no-pager", "--no-optional-locks", "--literal-pathspecs", "-c", "gc.auto=0" }, args)

	vim.system(cmd, { text = true }, function(result)
		if result.code ~= 0 then
			local err_msg = vim.trim(result.stderr or "")
			vim.notify(
				string.format("Git command failed: %s\n%s", table.concat(args, " "), err_msg),
				vim.log.levels.ERROR
			)
			callback({})
			return
		end
		local lines = vim.split(vim.trim(result.stdout), "\n", { trimempty = true })
		callback(lines)
	end)
end

function M.get_root()
	local cmd = { "git", "--no-pager", "rev-parse", "--show-toplevel" }
	local result = vim.system(cmd, { text = true }):wait()

	if result.code ~= 0 then
		vim.notify("Not in a git repository", vim.log.levels.ERROR)
		return nil
	end

	return vim.trim(result.stdout)
end

function M.get_review_path()
	local root = M.get_root()
	if not root then
		return nil
	end
	return root .. "/.review"
end

function M.is_review_buffer()
	return vim.fn.expand("%:t") == ".review"
end

function M.get_base()
	local path = M.get_review_path()
	if vim.fn.filereadable(path) == 1 then
		local lines = vim.fn.readfile(path)
		for _, line in ipairs(lines) do
			local base = line:match("<!%-%- base: (.+) %-%->")
			if base then
				return base
			end
		end
	end
	return "HEAD~1"
end

function M.start(base, label)
	local path = M.get_review_path()
	if not path then
		return
	end

	if vim.fn.filereadable(path) == 1 then
		vim.cmd("edit " .. path)
		return
	end

	git_command({ "diff", "--name-status", base }, function(files)
		vim.schedule(function()
			local lines = {
				"# Review: " .. label,
				"<!-- base: " .. base .. " -->",
				"",
			}
			for _, line in ipairs(files) do
				local status, file = line:match("^(%S+)%s+(.+)$")
				if status and file then
					table.insert(lines, "- [ ] " .. status .. " " .. file)
				end
			end
			vim.fn.writefile(lines, path)
			vim.cmd("edit " .. path)
		end)
	end)
end

function M.pick_and_start()
	local path = M.get_review_path()
	if not path then
		return
	end

	if vim.fn.filereadable(path) == 1 then
		vim.cmd("edit " .. path)
		return
	end

	local items = {}

	-- Get commits
	git_command({ "log", "-200", "--format=%h %s" }, function(commits)
		for _, c in ipairs(commits) do
			local hash, msg = c:match("^(%S+) (.+)$")
			if hash then
				table.insert(items, {
					text = "  " .. hash .. " " .. msg,
					base = hash,
					label = hash,
				})
			end
		end

		-- Get branches
		git_command({ "branch", "-a", "--format=%(refname:short)" }, function(branches)
			for _, b in ipairs(branches) do
				if not b:match("HEAD") then
					table.insert(items, {
						text = "  " .. b,
						base = b,
						label = "vs " .. b,
					})
				end
			end

			-- Check uncommitted changes
			git_command({ "diff", "--name-status", "HEAD" }, function(uncommitted)
				if #uncommitted > 0 and uncommitted[1] ~= "" then
					table.insert(items, 1, {
						text = "  Uncommitted changes",
						base = "HEAD",
						label = "uncommitted",
					})
				end

				-- Show picker with all collected items
				vim.schedule(function()
					vim.ui.select(items, {
						prompt = "Review Against",
						format_item = function(item)
							return item.text
						end,
					}, function(selected)
						if selected then
							M.start(selected.base, selected.label)
						end
					end)
				end)
			end)
		end)
	end)
end

function M.toggle_done()
	local line = vim.api.nvim_get_current_line()
	if line:match("^%- %[ %]") then
		line = line:gsub("^%- %[ %]", "- [x]")
	elseif line:match("^%- %[x%]") then
		line = line:gsub("^%- %[x%]", "- [ ]")
	end
	vim.api.nvim_set_current_line(line)
end

function M.open_file_diff()
	local line = vim.api.nvim_get_current_line()
	local file = line:match("^%- %[.%] %S+ (.+)$")
	if file then
		local root = M.get_root()
		if not root then
			return
		end
		vim.cmd("edit " .. root .. "/" .. file)
		vim.defer_fn(function()
			local ok, gitsigns = pcall(require, "gitsigns")
			if ok then
				gitsigns.change_base(M.get_base(), true)
			end
		end, 100)
	end
end

function M.finish()
	local path = M.get_review_path()
	if not path then
		return
	end

	if vim.fn.filereadable(path) == 1 then
		vim.fn.delete(path)
		pcall(vim.cmd, "bdelete " .. path)
		local ok, gitsigns = pcall(require, "gitsigns")
		if ok then
			gitsigns.reset_base(true)
		end
	end
end

function M.check()
	if M.is_review_buffer() then
		M.toggle_done()
		vim.cmd("write")
		return
	end

	local path = M.get_review_path()
	if not path or vim.fn.filereadable(path) ~= 1 then
		return
	end

	local root = M.get_root()
	if not root then
		return
	end

	local current = vim.fn.expand("%:p")
	local relative = current:gsub("^" .. vim.pesc(root) .. "/", "")

	local lines = vim.fn.readfile(path)
	for i, line in ipairs(lines) do
		if line:match("%- %[ %] %S+ " .. vim.pesc(relative) .. "$") then
			lines[i] = line:gsub("^%- %[ %]", "- [x]")
			vim.fn.writefile(lines, path)
			vim.notify("Checked: " .. relative, vim.log.levels.INFO)
			return
		end
	end
end

function M.pick_unchecked()
	local path = M.get_review_path()
	if not path or vim.fn.filereadable(path) ~= 1 then
		vim.notify("No review in progress", vim.log.levels.WARN)
		return
	end

	local root = M.get_root()
	if not root then
		return
	end

	local lines = vim.fn.readfile(path)
	local items = {}

	for _, line in ipairs(lines) do
		local status, file = line:match("^%- %[ %] (%S+) (.+)$")
		if status and file then
			table.insert(items, {
				text = status .. " " .. file,
				file = root .. "/" .. file,
			})
		end
	end

	if #items == 0 then
		vim.notify("All files reviewed!", vim.log.levels.INFO)
		return
	end

	vim.schedule(function()
		vim.ui.select(items, {
			prompt = "Unchecked Files",
			format_item = function(item)
				return item.text
			end,
		}, function(selected)
			if selected then
				vim.cmd("edit " .. selected.file)
				vim.defer_fn(function()
					local ok, gitsigns = pcall(require, "gitsigns")
					if ok then
						gitsigns.change_base(M.get_base(), true)
					end
				end, 100)
			end
		end)
	end)
end

function M.lazy_keys(opts)
	opts = opts or {}
	local keys = vim.tbl_deep_extend("force", M.defaults.keys, opts.keys or {})

	return {
		{ keys.start.lhs, M.pick_and_start, desc = keys.start.desc },
		{ keys.check.lhs, M.check, desc = keys.check.desc },
		{ keys.unchecked.lhs, M.pick_unchecked, desc = keys.unchecked.desc },
		{ keys.finish.lhs, M.finish, desc = keys.finish.desc },
	}
end

function M.register_icons()
	local ok_wk, wk = pcall(require, "which-key")
	if not ok_wk then
		return
	end

	local keys = M.config.keys
	if not keys then
		return
	end

	local group_icon = get_git_icon()

	wk.add({
		{ "<leader>r", group = "Review", icon = group_icon },
		{ keys.start.lhs, icon = "󰐊" },
		{ keys.check.lhs, icon = "󰄬" },
		{ keys.unchecked.lhs, icon = "󰍉" },
		{ keys.finish.lhs, icon = "󰓛" },
	})
end

local function setup_buffer_keymaps(bufnr)
	local keys = M.config.keys
	if not keys then
		return
	end

	local ok, wk = pcall(require, "which-key")
	if ok and keys.open_diff then
		wk.add({
			{ keys.open_diff.lhs, M.open_file_diff, desc = keys.open_diff.desc, icon = "󰈙", buffer = bufnr },
		})
	elseif keys.open_diff then
		vim.keymap.set(
			"n",
			keys.open_diff.lhs,
			M.open_file_diff,
			{ buffer = bufnr, desc = keys.open_diff.desc, silent = true }
		)
	end
end

local function setup_autocmds()
	local group = vim.api.nvim_create_augroup("ReviewNvim", { clear = true })

	vim.api.nvim_create_autocmd("BufEnter", {
		group = group,
		pattern = "*/.review",
		callback = function(ev)
			vim.bo[ev.buf].filetype = "markdown"
			setup_buffer_keymaps(ev.buf)
		end,
	})
end

function M.setup(opts)
	opts = opts or {}

	if opts.keys == false then
		M.config = vim.tbl_deep_extend("force", M.defaults, opts)
		M.config.keys = nil
	else
		M.config = vim.tbl_deep_extend("force", M.defaults, opts)
	end

	setup_autocmds()
	M.register_icons()
end

return M
