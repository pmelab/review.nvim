local root = vim.fn.getcwd()
package.path = package.path .. ";" .. root .. "/lua/?.lua"
package.path = package.path .. ";" .. root .. "/lua/?/init.lua"
package.path = package.path .. ";" .. root .. "/tests/?.lua"

local helpers = require "test_helpers"

describe("review.nvim", function()
	local review
	local repo_dir
	local cleanup_repo
	local original_dir

	before_each(function()
		package.loaded["review"] = nil
		review = require "review"

		original_dir = vim.fn.getcwd()
		repo_dir, cleanup_repo = helpers.create_temp_git_repo()
		vim.cmd("cd " .. repo_dir)
	end)

	after_each(function()
		local review_path = repo_dir .. "/.review"
		if vim.fn.filereadable(review_path) == 1 then
			vim.fn.delete(review_path)
		end

		vim.cmd("cd " .. original_dir)
		cleanup_repo()
	end)

	describe("Module Loading", function()
		it("loads without errors", function()
			assert.is_table(review)
		end)

		it("exports expected functions", function()
			assert.is_function(review.setup)
			assert.is_function(review.start)
			assert.is_function(review.check)
			assert.is_function(review.finish)
			assert.is_function(review.pick_and_start)
			assert.is_function(review.pick_unchecked)
			assert.is_function(review.toggle_done)
			assert.is_function(review.lazy_keys)
			assert.is_function(review.get_root)
			assert.is_function(review.get_base)
			assert.is_function(review.get_review_path)
			assert.is_function(review.is_review_buffer)
			assert.is_function(review.open_file_diff)
			assert.is_function(review.register_icons)
		end)
	end)

	describe("Configuration", function()
		it("has sensible defaults", function()
			assert.is_table(review.defaults)
			assert.is_table(review.defaults.keys)
			assert.are.equal("<leader>rs", review.defaults.keys.start.lhs)
			assert.are.equal("<leader>rc", review.defaults.keys.check.lhs)
			assert.are.equal("<leader>ru", review.defaults.keys.unchecked.lhs)
			assert.are.equal("<leader>rf", review.defaults.keys.finish.lhs)
			assert.are.equal("gd", review.defaults.keys.open_diff.lhs)
		end)

		it("merges custom config with defaults", function()
			review.setup {
				keys = {
					start = { lhs = "<leader>rr" },
				},
			}
			assert.are.equal("<leader>rr", review.config.keys.start.lhs)
			assert.are.equal("<leader>rc", review.config.keys.check.lhs)
		end)

		it("disables keys when keys = false", function()
			review.setup { keys = false }
			assert.is_nil(review.config.keys)
		end)
	end)

	describe("lazy_keys", function()
		it("returns table of 4 key specs", function()
			local keys = review.lazy_keys()
			assert.is_table(keys)
			assert.are.equal(4, #keys)
		end)

		it("includes correct default keymaps", function()
			local keys = review.lazy_keys()
			assert.are.equal("<leader>rs", keys[1][1])
			assert.are.equal("<leader>rc", keys[2][1])
			assert.are.equal("<leader>ru", keys[3][1])
			assert.are.equal("<leader>rf", keys[4][1])
		end)

		it("respects custom key overrides", function()
			local keys = review.lazy_keys {
				keys = { start = { lhs = "<leader>rr", desc = "Custom start" } },
			}
			assert.are.equal("<leader>rr", keys[1][1])
			assert.are.equal("Custom start", keys[1].desc)
		end)

		it("attaches correct functions to keys", function()
			local keys = review.lazy_keys()
			assert.are.equal(review.pick_and_start, keys[1][2])
			assert.are.equal(review.check, keys[2][2])
			assert.are.equal(review.pick_unchecked, keys[3][2])
			assert.are.equal(review.finish, keys[4][2])
		end)
	end)

	describe("get_root", function()
		it("returns git repository root", function()
			local root = review.get_root()
			assert.are.equal(vim.fn.resolve(repo_dir), vim.fn.resolve(root))
		end)
	end)

	describe("get_review_path", function()
		it("returns path to .review file", function()
			local path = review.get_review_path()
			assert.are.equal(vim.fn.resolve(repo_dir) .. "/.review", vim.fn.resolve(path))
		end)
	end)

	describe("start", function()
		it("creates .review file with correct format", function()
			helpers.add_commit(repo_dir, "file2.lua", { "-- new file" }, "add file2")

			local first_commit = vim.fn.system("git -C " .. repo_dir .. " rev-parse HEAD~1"):gsub("%s+", "")
			review.start(first_commit, "test-review")

			local resolved_repo = vim.fn.resolve(repo_dir)
			local review_path = resolved_repo .. "/.review"
			assert.are.equal(1, vim.fn.filereadable(review_path))

			local lines = vim.fn.readfile(review_path)
			assert.are.equal("# Review: test-review", lines[1])
			assert.is_true(lines[2]:match("<!%-%- base: " .. first_commit .. " %-%->") ~= nil)
			assert.are.equal("", lines[3])
			assert.is_true(lines[4]:match "%- %[ %] A file2.lua" ~= nil)
		end)

		it("opens existing review file instead of creating new", function()
			local resolved_repo = vim.fn.resolve(repo_dir)
			local review_path = resolved_repo .. "/.review"
			vim.fn.writefile({ "# Existing review" }, review_path)

			review.start("HEAD", "new-review")

			local lines = vim.fn.readfile(review_path)
			assert.are.equal("# Existing review", lines[1])
		end)

		it("handles multiple changed files", function()
			helpers.add_commit(repo_dir, "src/a.lua", { "-- a" }, "add a")
			helpers.add_commit(repo_dir, "src/b.lua", { "-- b" }, "add b")
			helpers.add_commit(repo_dir, "src/c.lua", { "-- c" }, "add c")

			local base = vim.fn.system("git -C " .. repo_dir .. " rev-parse HEAD~3"):gsub("%s+", "")
			review.start(base, "multi-file")

			local resolved_repo = vim.fn.resolve(repo_dir)
			local lines = vim.fn.readfile(resolved_repo .. "/.review")
			local file_count = 0
			for _, line in ipairs(lines) do
				if line:match "^%- %[ %]" then
					file_count = file_count + 1
				end
			end
			assert.are.equal(3, file_count)
		end)
	end)

	describe("get_base", function()
		it("extracts base from review file", function()
			local review_path = repo_dir .. "/.review"
			vim.fn.writefile({
				"# Review: abc123",
				"<!-- base: abc123 -->",
				"",
				"- [ ] M file.lua",
			}, review_path)

			local base = review.get_base()
			assert.are.equal("abc123", base)
		end)

		it("returns HEAD~1 when no review file exists", function()
			local base = review.get_base()
			assert.are.equal("HEAD~1", base)
		end)

		it("returns HEAD~1 when review file has no base comment", function()
			local review_path = repo_dir .. "/.review"
			vim.fn.writefile({
				"# Review: test",
				"- [ ] M file.lua",
			}, review_path)

			local base = review.get_base()
			assert.are.equal("HEAD~1", base)
		end)

		it("handles complex base refs", function()
			local review_path = repo_dir .. "/.review"
			vim.fn.writefile({
				"# Review: feature branch",
				"<!-- base: origin/main -->",
			}, review_path)

			local base = review.get_base()
			assert.are.equal("origin/main", base)
		end)
	end)

	describe("toggle_done", function()
		it("toggles unchecked to checked", function()
			local buf = helpers.create_buffer { "- [ ] M src/file.lua" }
			vim.api.nvim_win_set_cursor(0, { 1, 0 })

			review.toggle_done()

			local line = vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1]
			assert.are.equal("- [x] M src/file.lua", line)

			helpers.delete_buffer(buf)
		end)

		it("toggles checked to unchecked", function()
			local buf = helpers.create_buffer { "- [x] M src/file.lua" }
			vim.api.nvim_win_set_cursor(0, { 1, 0 })

			review.toggle_done()

			local line = vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1]
			assert.are.equal("- [ ] M src/file.lua", line)

			helpers.delete_buffer(buf)
		end)

		it("ignores header lines", function()
			local buf = helpers.create_buffer { "# Review: abc123" }
			vim.api.nvim_win_set_cursor(0, { 1, 0 })

			review.toggle_done()

			local line = vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1]
			assert.are.equal("# Review: abc123", line)

			helpers.delete_buffer(buf)
		end)

		it("ignores base comment lines", function()
			local buf = helpers.create_buffer { "<!-- base: HEAD -->" }
			vim.api.nvim_win_set_cursor(0, { 1, 0 })

			review.toggle_done()

			local line = vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1]
			assert.are.equal("<!-- base: HEAD -->", line)

			helpers.delete_buffer(buf)
		end)

		it("ignores empty lines", function()
			local buf = helpers.create_buffer { "" }
			vim.api.nvim_win_set_cursor(0, { 1, 0 })

			review.toggle_done()

			local line = vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1]
			assert.are.equal("", line)

			helpers.delete_buffer(buf)
		end)
	end)

	describe("check", function()
		it("marks current file as checked in review file", function()
			local resolved_repo = vim.fn.resolve(repo_dir)
			local review_path = resolved_repo .. "/.review"
			vim.fn.writefile({
				"# Review: test",
				"<!-- base: HEAD~1 -->",
				"",
				"- [ ] M file1.lua",
				"- [ ] A file2.lua",
			}, review_path)

			vim.cmd("edit " .. resolved_repo .. "/file1.lua")

			review.check()

			local lines = vim.fn.readfile(review_path)
			assert.are.equal("- [x] M file1.lua", lines[4])
			assert.are.equal("- [ ] A file2.lua", lines[5])
		end)

		it("does nothing when no review file exists", function()
			vim.cmd("edit " .. repo_dir .. "/file1.lua")

			assert.has_no.errors(function()
				review.check()
			end)
		end)

		it("does nothing when file not in review", function()
			local review_path = repo_dir .. "/.review"
			vim.fn.writefile({
				"# Review: test",
				"<!-- base: HEAD~1 -->",
				"",
				"- [ ] M other.lua",
			}, review_path)

			vim.cmd("edit " .. repo_dir .. "/file1.lua")

			review.check()

			local lines = vim.fn.readfile(review_path)
			assert.are.equal("- [ ] M other.lua", lines[4])
		end)
	end)

	describe("pick_unchecked", function()
		it("collects unchecked files from review", function()
			local review_path = repo_dir .. "/.review"
			vim.fn.writefile({
				"# Review: test",
				"<!-- base: HEAD~1 -->",
				"",
				"- [x] M file1.lua",
				"- [ ] A file2.lua",
				"- [ ] M file3.lua",
			}, review_path)

			local captured_items
			vim.ui.select = function(items, opts, callback)
				captured_items = items
			end

			review.pick_unchecked()

			assert.are.equal(2, #captured_items)
			assert.are.equal("A file2.lua", captured_items[1].text)
			assert.are.equal("M file3.lua", captured_items[2].text)
		end)

		it("includes correct file paths in items", function()
			local review_path = repo_dir .. "/.review"
			vim.fn.writefile({
				"# Review: test",
				"<!-- base: HEAD~1 -->",
				"",
				"- [ ] M src/deep/file.lua",
			}, review_path)

			local captured_items
			vim.ui.select = function(items, opts, callback)
				captured_items = items
			end

			review.pick_unchecked()

			assert.are.equal(vim.fn.resolve(repo_dir) .. "/src/deep/file.lua", vim.fn.resolve(captured_items[1].file))
		end)

		it("notifies when all files reviewed", function()
			local review_path = repo_dir .. "/.review"
			vim.fn.writefile({
				"# Review: test",
				"<!-- base: HEAD~1 -->",
				"",
				"- [x] M file1.lua",
			}, review_path)

			local notified_msg
			local original_notify = vim.notify
			vim.notify = function(msg, level)
				notified_msg = msg
			end

			review.pick_unchecked()

			assert.are.equal("All files reviewed!", notified_msg)
			vim.notify = original_notify
		end)

		it("notifies when no review in progress", function()
			local notified_msg
			local original_notify = vim.notify
			vim.notify = function(msg, level)
				notified_msg = msg
			end

			review.pick_unchecked()

			assert.are.equal("No review in progress", notified_msg)
			vim.notify = original_notify
		end)

		it("opens selected file when callback invoked", function()
			helpers.add_commit(repo_dir, "target.lua", { "-- target" }, "add target")

			local review_path = repo_dir .. "/.review"
			vim.fn.writefile({
				"# Review: test",
				"<!-- base: HEAD~1 -->",
				"",
				"- [ ] A target.lua",
			}, review_path)

			vim.ui.select = function(items, opts, callback)
				callback(items[1])
			end

			review.pick_unchecked()

			local current_file = vim.fn.expand "%:t"
			assert.are.equal("target.lua", current_file)
		end)

		it("does nothing when selection cancelled", function()
			local review_path = repo_dir .. "/.review"
			vim.fn.writefile({
				"# Review: test",
				"<!-- base: HEAD~1 -->",
				"",
				"- [ ] A file.lua",
			}, review_path)

			local original_buf = vim.api.nvim_get_current_buf()

			vim.ui.select = function(items, opts, callback)
				callback(nil)
			end

			review.pick_unchecked()

			assert.are.equal(original_buf, vim.api.nvim_get_current_buf())
		end)
	end)

	describe("pick_and_start", function()
		it("shows commits in picker", function()
			helpers.add_commit(repo_dir, "file2.lua", { "-- new" }, "second commit")

			local captured_items
			vim.ui.select = function(items, opts, callback)
				captured_items = items
			end

			review.pick_and_start()

			local has_commit = false
			for _, item in ipairs(captured_items) do
				if item.text:match "^  " then
					has_commit = true
					break
				end
			end
			assert.is_true(has_commit)
		end)

		it("shows branches in picker", function()
			local captured_items
			vim.ui.select = function(items, opts, callback)
				captured_items = items
			end

			review.pick_and_start()

			local has_branch = false
			for _, item in ipairs(captured_items) do
				if item.text:match "^  " then
					has_branch = true
					break
				end
			end
			assert.is_true(has_branch)
		end)

		it("starts review when commit selected", function()
			helpers.add_commit(repo_dir, "file2.lua", { "-- new" }, "second commit")

			vim.ui.select = function(items, opts, callback)
				for _, item in ipairs(items) do
					if item.text:match "^  " then
						callback(item)
						return
					end
				end
			end

			review.pick_and_start()

			assert.are.equal(1, vim.fn.filereadable(repo_dir .. "/.review"))
		end)

		it("does nothing when selection cancelled", function()
			vim.ui.select = function(items, opts, callback)
				callback(nil)
			end

			review.pick_and_start()

			assert.are.equal(0, vim.fn.filereadable(repo_dir .. "/.review"))
		end)

		it("opens existing review instead of showing picker", function()
			local review_path = repo_dir .. "/.review"
			vim.fn.writefile({ "# Existing" }, review_path)

			local picker_shown = false
			vim.ui.select = function(items, opts, callback)
				picker_shown = true
			end

			review.pick_and_start()

			assert.is_false(picker_shown)
			assert.are.equal(".review", vim.fn.expand "%:t")
		end)
	end)

	describe("Uncommitted Changes", function()
		it("shows uncommitted option when staged changes exist", function()
			helpers.create_uncommitted_changes(repo_dir, "dirty.lua", { "-- dirty" })
			vim.fn.system("git -C " .. repo_dir .. " add dirty.lua")

			local captured_items
			vim.ui.select = function(items, opts, callback)
				captured_items = items
			end

			review.pick_and_start()

			assert.are.equal("  Uncommitted changes", captured_items[1].text)
			assert.are.equal("HEAD", captured_items[1].base)
			assert.are.equal("uncommitted", captured_items[1].label)
		end)

		it("shows uncommitted option when unstaged changes exist", function()
			vim.fn.writefile({ "-- modified" }, repo_dir .. "/file1.lua")

			local captured_items
			vim.ui.select = function(items, opts, callback)
				captured_items = items
			end

			review.pick_and_start()

			assert.are.equal("  Uncommitted changes", captured_items[1].text)
		end)

		it("omits uncommitted option when working tree is clean", function()
			local captured_items
			vim.ui.select = function(items, opts, callback)
				captured_items = items
			end

			review.pick_and_start()

			assert.is_not.equal("  Uncommitted changes", captured_items[1].text)
		end)

		it("starts review against HEAD when uncommitted selected", function()
			helpers.create_uncommitted_changes(repo_dir, "dirty.lua", { "-- dirty" })
			vim.fn.system("git -C " .. repo_dir .. " add dirty.lua")

			vim.ui.select = function(items, opts, callback)
				callback(items[1])
			end

			review.pick_and_start()

			local lines = vim.fn.readfile(repo_dir .. "/.review")
			assert.are.equal("# Review: uncommitted", lines[1])
			assert.are.equal("<!-- base: HEAD -->", lines[2])
		end)
	end)

	describe("finish", function()
		it("deletes review file", function()
			local resolved_repo = vim.fn.resolve(repo_dir)
			local review_path = resolved_repo .. "/.review"
			vim.fn.writefile({ "# Review: test" }, review_path)
			vim.cmd("edit " .. review_path)

			review.finish()

			assert.are.equal(0, vim.fn.filereadable(review_path))
		end)

		it("does nothing when no review file exists", function()
			assert.has_no.errors(function()
				review.finish()
			end)
		end)
	end)

	describe("Optional Dependencies", function()
		it("works without gitsigns", function()
			assert.has_no.errors(function()
				review.setup()
				review.finish()
			end)
		end)

		it("works without which-key", function()
			assert.has_no.errors(function()
				review.setup()
				review.register_icons()
			end)
		end)

		it("works without mini.icons", function()
			assert.has_no.errors(function()
				review.setup()
			end)
		end)
	end)
end)
