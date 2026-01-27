# review.nvim

Review git diffs file-by-file with a checklist workflow.

## Features

- Pick a commit or branch to review against
- Creates a `.review` checklist file in repo root
- Open file diffs with gitsigns showing changes against review base
- Mark files as reviewed from any buffer
- Pick from unchecked files list

## Requirements

- Neovim >= 0.10 (for `vim.system()`)
- Git

## Recommended

- [lewis6991/gitsigns.nvim](https://github.com/lewis6991/gitsigns.nvim) - inline diff display
- [folke/which-key.nvim](https://github.com/folke/which-key.nvim) - keymap hints and icons
- [echasnovski/mini.icons](https://github.com/echasnovski/mini.icons) - git icons
- A `vim.ui.select` provider (e.g. [snacks.nvim](https://github.com/folke/snacks.nvim), [dressing.nvim](https://github.com/stevearc/dressing.nvim), [fzf-lua](https://github.com/ibhagwan/fzf-lua))

## Install

### lazy.nvim

```lua
{
  "pmelab/review.nvim",
  keys = function()
    return require("review").lazy_keys()
  end,
  config = function()
    require("review").setup()
  end,
}
```

## Configuration

### Defaults

```lua
require("review").setup({
  keys = {
    start = { lhs = "<leader>rs", desc = "Start review" },
    check = { lhs = "<leader>rc", desc = "Check file" },
    unchecked = { lhs = "<leader>ru", desc = "Pick unchecked" },
    finish = { lhs = "<leader>rf", desc = "Finish review" },
    open_diff = { lhs = "gd", desc = "Open file diff" },  -- buffer-local in .review
  },
})
```

Icons are automatically provided when both mini.icons and which-key are available:

- `<leader>r` group uses git icon from mini.icons
- Individual keys use semantic icons (play, checkmark, search, stop, diff)

### Custom keybindings

Pass options to `lazy_keys()` to customize global keybindings:

```lua
{
  keys = function()
    return require("review").lazy_keys({
      keys = {
        start = { lhs = "<leader>rr", desc = "Start review" },
      },
    })
  end,
}
```

### Disable keybindings

Omit `keys` from the lazy spec and manage keybindings yourself:

```lua
{
  "pmelab/review.nvim",
  config = function()
    require("review").setup({ keys = false })
    -- Manual keybindings
    vim.keymap.set("n", "<leader>rs", require("review").pick_and_start)
    vim.keymap.set("n", "<leader>rc", require("review").check)
    vim.keymap.set("n", "<leader>ru", require("review").pick_unchecked)
    vim.keymap.set("n", "<leader>rf", require("review").finish)
  end,
}
```

## Keybindings

| Key          | Description                       | Scope          |
| ------------ | --------------------------------- | -------------- |
| `<leader>rs` | Start review (pick commit/branch) | Global         |
| `<leader>rc` | Check current file as reviewed    | Global         |
| `<leader>ru` | Pick from unchecked files         | Global         |
| `<leader>rf` | Finish review (delete .review)    | Global         |
| `gd`         | Open file diff under cursor       | .review buffer |

## Usage

1. `<leader>rs` - Pick a commit or branch to review against
2. Navigate to files using `gd` in the `.review` buffer or `<leader>ru`
3. Review changes (gitsigns shows diff against review base)
4. `<leader>rc` - Mark file as reviewed
5. `<leader>rf` - Finish review when done

## API

```lua
local review = require("review")

review.pick_and_start()  -- Pick commit/branch and start review
review.start(base, label) -- Start review against specific base
review.check()           -- Mark current file as reviewed
review.pick_unchecked()  -- Pick from unchecked files
review.finish()          -- End review, delete .review file
review.open_file_diff()  -- Open file under cursor in .review
review.get_base()        -- Get current review base ref
review.get_root()        -- Get git repo root
review.lazy_keys(opts)   -- Returns lazy.nvim keys spec
```
