" Minimal Neovim configuration for testing review.nvim
set nocompatible
set hidden
set noswapfile
set nobackup
set nowritebackup
set noundofile
set shortmess+=c
set shortmess+=A
set shortmess+=I
set shortmess+=W

lua << EOF
local root = vim.fn.getcwd()

-- Bootstrap plenary.nvim directly (no lazy.nvim)
local plenary_path = vim.fn.stdpath("data") .. "/site/pack/test/start/plenary.nvim"
if not (vim.uv or vim.loop).fs_stat(plenary_path) then
  vim.fn.system({
    "git", "clone", "--filter=blob:none",
    "https://github.com/nvim-lua/plenary.nvim.git",
    plenary_path
  })
end
vim.opt.rtp:prepend(plenary_path)
vim.cmd("runtime plugin/plenary.vim")

-- Add plugin to runtime path
vim.opt.rtp:prepend(root)

-- Add plugin lua directory to package path
package.path = package.path .. ";" .. root .. "/lua/?.lua"
package.path = package.path .. ";" .. root .. "/lua/?/init.lua"

-- Add test helpers to package path
package.path = package.path .. ";" .. root .. "/tests/?.lua"
EOF
