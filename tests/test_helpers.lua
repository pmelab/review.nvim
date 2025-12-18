local M = {}

function M.create_temp_git_repo()
	local tmp_dir = vim.fn.tempname()
	vim.fn.mkdir(tmp_dir, "p")

	vim.fn.system("git init " .. tmp_dir)
	vim.fn.system("git -C " .. tmp_dir .. " config user.email 'test@test.com'")
	vim.fn.system("git -C " .. tmp_dir .. " config user.name 'Test'")
	vim.fn.system("git -C " .. tmp_dir .. " config commit.gpgsign false")

	local file1 = tmp_dir .. "/file1.lua"
	vim.fn.writefile({ "-- initial" }, file1)
	vim.fn.system("git -C " .. tmp_dir .. " add .")
	vim.fn.system("git -C " .. tmp_dir .. " commit -m 'initial'")

	return tmp_dir, function()
		vim.fn.delete(tmp_dir, "rf")
	end
end

function M.add_commit(repo_dir, filename, content, message)
	local filepath = repo_dir .. "/" .. filename
	local dir = vim.fn.fnamemodify(filepath, ":h")
	if vim.fn.isdirectory(dir) == 0 then
		vim.fn.mkdir(dir, "p")
	end
	vim.fn.writefile(content, filepath)
	vim.fn.system("git -C " .. repo_dir .. " add " .. filename)
	vim.fn.system("git -C " .. repo_dir .. " commit -m '" .. message .. "'")
end

function M.create_uncommitted_changes(repo_dir, filename, content)
	local filepath = repo_dir .. "/" .. filename
	local dir = vim.fn.fnamemodify(filepath, ":h")
	if vim.fn.isdirectory(dir) == 0 then
		vim.fn.mkdir(dir, "p")
	end
	vim.fn.writefile(content, filepath)
end

function M.create_buffer(content)
	local buf = vim.api.nvim_create_buf(true, false)
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, content)
	vim.api.nvim_set_current_buf(buf)
	return buf
end

function M.delete_buffer(buf)
	if vim.api.nvim_buf_is_valid(buf) then
		vim.api.nvim_buf_delete(buf, { force = true })
	end
end

return M
