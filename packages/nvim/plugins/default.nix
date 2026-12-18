{ pkgs, ... }:
{
  imports = [
    ./completion.nix
    ./oil.nix
    ./color-scheme.nix
    ./dashboard.nix
    ./workspaces.nix
    ./gitsigns.nix
    ./textobjs.nix
    ./terminal.nix
    ./fzf-lua
  ];

  vim = {
    mini.pairs.enable = true;
    mini.bufremove.enable = true;
    visuals.fidget-nvim.enable = true;
    visuals.nvim-web-devicons.enable = true;

    notify.nvim-notify = {
      enable = true;
      # nvf position option is wrong
      setupOpts.top_down = false;
    };

    mini.surround = {
      enable = true;
      setupOpts = {
        highlight_duration = 2000;
        mappings = {
          add = "<LEADER>aa";
          delete = "<LEADER>ad";
          find = "<LEADER>af";
          find_left = "<leader>aF";
          highlight = "<LEADER>ah";
          replace = "<LEADER>ar";
          update_n_line = "<LEADER>an";
        };
      };
    };

    # nvf module is overcomplicated
    extraPlugins."leap.nvim" = {
      package = pkgs.vimPlugins.leap-nvim;
      setup = ''
        vim.keymap.set({'n', 'x', 'o'}, 's', '<Plug>(leap-forward)')
        vim.keymap.set({'n', 'x', 'o'}, 'S', '<Plug>(leap-backward)')
        vim.keymap.set('n', 'gs', '<Plug>(leap-from-window)')
      '';
    };

    extraPlugins."blink.indent" = {
      package = pkgs.vimPlugins.blink-indent;
      setup =
        # lua
        ''
          require("blink.indent").setup({
            static = { char = "│", highlights = { "LineNr" } },
            scope = { enabled = false },
          })
        '';
    };

    extraPlugins."heirline-nvim" = {
      package = pkgs.vimPlugins.heirline-nvim;
      setup = "dofile('${./statusline.lua}')";
    };

    lazy.plugins."tabular" = {
      enabled = true;
      package = pkgs.vimPlugins.tabular;
      lazy = true;
      cmd = [ "Tabularize" ];
    };
  };
}
