clear; clc; close all;

%% Nominal Constants & Spacecraft Parameters

base_params.RE    = 6371e3;      % Earth radius [m]
base_params.g0    = 9.80665;     % Sea-level gravity [m/s^2]
base_params.P0    = 101325;      % Nominal sea-level pressure [Pa]
base_params.T_iso = 250;         % Representative isothermal temp [K]
base_params.R_air = 287.05;      % Specific gas constant for air [J/(kg*K)]
base_params.H = (base_params.R_air * base_params.T_iso) ...
                / base_params.g0; % Scale height [m]

base_params.m     = 5500;        % Spacecraft mass [kg]
base_params.S     = 12.0;        % Cross-sectional area [m^2]
base_params.CD    = 1.35;        % Drag coefficient [-]
base_params.CL    = 0.35;        % Lift coefficient [-]
base_params.sigma = deg2rad(0);  % Bank angle [rad]

% Original low Earth orbit initial conditions
base_params.h0     = 120e3;
base_params.v0     = 7800;
base_params.gamma0 = deg2rad(-2);

%% Apollo 7 - G-Load Calibration

apollo7_params = base_params;

apollo7_params.m     = 5608.26;      % Entry mass [kg]
apollo7_params.S     = 12.02;        % Reference area [m^2]
apollo7_params.CD    = 1.27372;      % Drag coefficient
apollo7_params.CL    = 0.388486;     % Lift coefficient
% Approximate bank schedule fitted to the Apollo 7 g-load estimates.
% The resulting error measures the fit to those same data.
% NASA Apollo 7 Mission Report, figures 3-5(d) and 5.16-28
% https://www.ibiblio.org/apollo/Documents/A07_MissionReport.pdf#page=66
apollo7_params.bank_time = [ ...
    0   163 173 176 182 213 222 241 247 250 ...
    255 271 276 281 286 295 304 321 334 341 ...
    356 368 373 386 394 397 403 408 417 420 ...
    426 430 443 453 459 465 478 489 492 495 ...
    498 505 509 519 526 530 536 552 557 572 ...
    581 592 597];

apollo7_params.bank_angle = unwrap(deg2rad([ ...
      0    0  -14  -33  -56  -54  -57  -54  -44  -50 ...
    -42  -71  -71  -25   47   54   54   43   56   62 ...
     46   60   65   50   56   35  -25  -30  -58  -55 ...
    -69  -65  -86  -72   25   64   58   70   60  -40 ...
    -68  -85  -82  -97 -180  100   83   73   62   72 ...
     60   66   66]));

apollo7_params.h0     = 121920;
apollo7_params.v0     = 7877.98272;
apollo7_params.gamma0 = deg2rad(-2.072);

%% STS-5 Parameters

sts5_params = base_params;

sts5_params.m = 203776 * 0.45359237; % Entry mass [kg]
sts5_params.S = 249.91; % Reference area [m^2]

sts5_params.h0 = 121920; % Initial altitude [m]
sts5_params.v0 = 7437.1; % Initial velocity [m/s]

sts5_params.CD = 0.876; % Drag coefficient
sts5_params.CL = 0.962; % Lift coefficient

% Initial flight-path angle
% Sourced from NASA's STS-5 trajectory data
sts5_params.gamma0 = deg2rad(-1.2);

% Modelling assumption: constant bank angle
sts5_params.sigma = deg2rad(60);

%% Select Validation Case

selected_params = base_params;  % Use apollo7_params or sts5_params for other cases.

h0     = selected_params.h0;
v0     = selected_params.v0;
gamma0 = selected_params.gamma0;

%% Nominal Initial Conditions & Monte Carlo Settings

h_stop = 10e3;                   % Cutoff altitude [m]
tspan  = [0, 3000];

N_RUNS   = 100;                  % Number of Monte Carlo runs
sigma_P  = 0.12;                 % 12% std dev in atmospheric pressure
sigma_g0 = 0;                    % deg2rad(0.15) = 0.15 deg std dev in entry angle - Set to 0 for no variation

options = odeset('Events', @(t, y) altitude_event(t, y, h_stop), ...
                 'RelTol', 1e-8, 'AbsTol', 1e-8, 'MaxStep', 1);

%% Build Interactive UI

defaults.h_stop   = h_stop;
defaults.tspan    = tspan;
defaults.N_RUNS   = N_RUNS;
defaults.sigma_P  = sigma_P;
defaults.sigma_g0 = sigma_g0;
defaults.options  = options;

cases = define_cases(base_params, apollo7_params, sts5_params);

init_idx = 1;
for k = 1:numel(cases)
    if isequal(selected_params, cases(k).params)
        init_idx = k;
        break;
    end
end

fig = uifigure('Name', 'Spacecraft Re-entry Simulator', ...
               'Position', [80, 60, 1280, 760], ...
               'HandleVisibility', 'on');

main_grid = uigridlayout(fig, [2, 2]);
main_grid.ColumnWidth   = {'1x', 340};
main_grid.RowHeight     = {34, '1x'};
main_grid.Padding       = [10 10 10 10];
main_grid.ColumnSpacing = 10;
main_grid.RowSpacing    = 8;

% --- Top Bar: Always-Visible Simulation Status ---
app.lbl_status_top = uilabel(main_grid, ...
    'Text', 'Status: Ready.', ...
    'HorizontalAlignment', 'center', ...
    'FontWeight', 'bold', ...
    'FontSize', 13, ...
    'WordWrap', 'on', ...
    'BackgroundColor', [0.92, 0.94, 0.96], ...
    'FontColor', [0.15, 0.20, 0.25]);
app.lbl_status_top.Layout.Row    = 1;
app.lbl_status_top.Layout.Column = [1 2];

% --- Left Column: Tabbed Graphs & Written Results ---
app.tg = uitabgroup(main_grid);
app.tg.Layout.Row    = 2;
app.tg.Layout.Column = 1;

app.tab_eval    = uitab(app.tg, 'Title', 'Calibration');
app.tab_metrics = uitab(app.tg, 'Title', 'G-Force & Temp');
app.tab_traj    = uitab(app.tg, 'Title', 'Trajectories');
app.tab_results = uitab(app.tg, 'Title', 'Results');

% G-Force & Temperature tab (includes human survival banner)
met_grid = uigridlayout(app.tab_metrics, [3, 1]);
met_grid.RowHeight = {34, '1x', '1x'};

app.lbl_survival = uilabel(met_grid, 'Text', 'Calculating...', ...
    'HorizontalAlignment', 'center', 'FontWeight', 'bold', 'WordWrap', 'on');
app.ax_g = uiaxes(met_grid);
app.ax_T = uiaxes(met_grid);

% Trajectories tab
traj_grid = uigridlayout(app.tab_traj, [3, 1]);
traj_grid.RowHeight = {'1x', '1x', '1x'};

app.ax_h     = uiaxes(traj_grid);
app.ax_v     = uiaxes(traj_grid);
app.ax_gamma = uiaxes(traj_grid);

% Written Results tab
res_grid = uigridlayout(app.tab_results, [1, 1]);
app.txt_results = uitextarea(res_grid, 'Editable', 'off', ...
    'FontName', 'Courier New', 'FontSize', 12);

% --- Right Column: Controls Panel ---
ctrl_panel = uipanel(main_grid, 'Title', 'Parameters & Controls');
ctrl_panel.Layout.Row    = 2;
ctrl_panel.Layout.Column = 2;

ctrl_grid = uigridlayout(ctrl_panel, [41, 2]);
ctrl_grid.ColumnWidth = {'1.8x', '1x'};
ctrl_grid.RowSpacing  = 3;
ctrl_grid.Padding     = [8 8 8 8];
ctrl_grid.Scrollable  = 'on';
ctrl_grid.RowHeight   = { ...
    18, 28, ...                                   % 1-2:   case selector
    22, 22, 22, 22, ...                           % 3-6:   checkboxes
    22, ...                                       % 7:     MC section header
    18, 40, 8, 18, 40, 8, 18, 40, ...             % 8-15:  N_RUNS, sigma_P, sigma_g0
    22, ...                                       % 16:    vehicle/entry header
    18, 40, 8, 18, 40, 8, 18, 40, 8, 18, 40, ...  % 17-27: h0, v0, gamma0, m
    8, 18, 40, 8, 18, 40, 8, 18, 40, 8, 18, 40, ... % 28-39: S, CD, CL, sigma
    32, 22};                                      % 40-41: buttons, status

app.ctrl_grid        = ctrl_grid;
app.base_row_heights = ctrl_grid.RowHeight;

% Case selector dropdown
lbl_case = uilabel(ctrl_grid, 'Text', 'Select Model / Dataset:', 'FontWeight', 'bold');
lbl_case.Layout.Row    = 1;
lbl_case.Layout.Column = [1 2];

app.dd_case = uidropdown(ctrl_grid, ...
    'Items',     {cases.label}, ...
    'ItemsData', {cases.id}, ...
    'Value',     cases(init_idx).id, ...
    'ValueChangedFcn', @(src, ~) on_case_changed(src, fig));
app.dd_case.Layout.Row    = 2;
app.dd_case.Layout.Column = [1 2];

% Checkboxes
app.chk_surv = uicheckbox(ctrl_grid, ...
    'Text', 'Show human survival g-limits', 'Value', true, ...
    'ValueChangedFcn', @(~, ~) on_survival_toggle(fig));
app.chk_surv.Layout.Row    = 3;
app.chk_surv.Layout.Column = [1 2];

% Shown only for cases with show_stoch_toggle = true (e.g., Apollo 7, STS-5)
app.chk_noiseP = uicheckbox(ctrl_grid, ...
    'Text', 'Enable stochastic air density (sigma_P)', 'Value', true, ...
    'ValueChangedFcn', @(~, ~) on_checkbox_noise_changed(fig));
app.chk_noiseP.Layout.Row    = 4;
app.chk_noiseP.Layout.Column = [1 2];

app.chk_noiseg0 = uicheckbox(ctrl_grid, ...
    'Text', 'Enable entry-angle noise (sigma_g0)', 'Value', (sigma_g0 > 0), ...
    'ValueChangedFcn', @(~, ~) on_checkbox_noise_changed(fig));
app.chk_noiseg0.Layout.Row    = 5;
app.chk_noiseg0.Layout.Column = [1 2];

app.chk_auto = uicheckbox(ctrl_grid, ...
    'Text', 'Auto-update on slider release', 'Value', false);
app.chk_auto.Layout.Row    = 6;
app.chk_auto.Layout.Column = [1 2];

% Monte Carlo sliders
lbl_mc = uilabel(ctrl_grid, 'Text', 'Monte Carlo Settings', 'FontWeight', 'bold');
lbl_mc.Layout.Row    = 7;
lbl_mc.Layout.Column = [1 2];

[app.sld_N, app.lbl_N, lbl_N_name] = make_slider(ctrl_grid, 8, ...
    'Monte Carlo Runs (N)', [10, 500], N_RUNS, ...
    @(v) sprintf('%d', round(v)), fig);

[app.sld_sigmaP, app.lbl_sigmaP, lbl_sigmaP_name] = make_slider(ctrl_grid, 11, ...
    'Pressure Noise (sigma_P)', [0, 30], sigma_P * 100, ...
    @(v) sprintf('%.1f %%', v), fig);

sig_g0_init_deg = rad2deg(sigma_g0);
if sig_g0_init_deg == 0
    sig_g0_init_deg = 0.15; % Matches comment default when checkbox is enabled
end
[app.sld_sigmag0, app.lbl_sigmag0, lbl_sigmag0_name] = make_slider(ctrl_grid, 14, ...
    'Angle Noise (sigma_g0)', [0, 1], sig_g0_init_deg, ...
    @(v) sprintf('%.2f deg', v), fig);

% Entry & vehicle parameter sliders
lbl_veh = uilabel(ctrl_grid, 'Text', 'Entry & Vehicle Parameters', 'FontWeight', 'bold');
lbl_veh.Layout.Row    = 16;
lbl_veh.Layout.Column = [1 2];

[app.sld_h0, app.lbl_h0, lbl_h0_name] = make_slider(ctrl_grid, 17, ...
    'Altitude (h0)', [80, 150], h0 / 1e3, ...
    @(v) sprintf('%.2f km', v), fig);

[app.sld_v0, app.lbl_v0, lbl_v0_name] = make_slider(ctrl_grid, 20, ...
    'Velocity (v0)', [6000, 11500], v0, ...
    @(v) sprintf('%.1f m/s', v), fig);

[app.sld_gamma0, app.lbl_gamma0, lbl_gamma0_name] = make_slider(ctrl_grid, 23, ...
    'Entry Angle (gamma0)', [-10, -0.5], rad2deg(gamma0), ...
    @(v) sprintf('%.3f deg', v), fig);

[app.sld_m, app.lbl_m, lbl_m_name] = make_slider(ctrl_grid, 26, ...
    'Mass (m)', cases(init_idx).m_limits, selected_params.m, ...
    @(v) sprintf('%.1f kg', v), fig);

[app.sld_S, app.lbl_S, lbl_S_name] = make_slider(ctrl_grid, 29, ...
    'Area (S)', cases(init_idx).S_limits, selected_params.S, ...
    @(v) sprintf('%.2f m^2', v), fig);

[app.sld_CD, app.lbl_CD, lbl_CD_name] = make_slider(ctrl_grid, 32, ...
    'Drag Coeff (CD)', [0.5, 2.5], selected_params.CD, ...
    @(v) sprintf('%.4f', v), fig);

[app.sld_CL, app.lbl_CL, lbl_CL_name] = make_slider(ctrl_grid, 35, ...
    'Lift Coeff (CL)', [0, 1], selected_params.CL, ...
    @(v) sprintf('%.4f', v), fig);

[app.sld_sigma, app.lbl_sigma, lbl_sigma_name] = make_slider(ctrl_grid, 38, ...
    'Bank Angle (sigma)', [-180, 180], rad2deg(selected_params.sigma), ...
    @(v) sprintf('%.1f deg', v), fig);

% Register slider groups so cases can hide non-editable controls cleanly
app.slider_map.N        = slider_entry(lbl_N_name,        app.lbl_N,        app.sld_N,        8,  []);
app.slider_map.sigma_P  = slider_entry(lbl_sigmaP_name,  app.lbl_sigmaP,  app.sld_sigmaP,  11, 10);
app.slider_map.sigma_g0 = slider_entry(lbl_sigmag0_name, app.lbl_sigmag0, app.sld_sigmag0, 14, 13);
app.slider_map.h0       = slider_entry(lbl_h0_name,       app.lbl_h0,       app.sld_h0,       17, []);
app.slider_map.v0       = slider_entry(lbl_v0_name,       app.lbl_v0,       app.sld_v0,       20, 19);
app.slider_map.gamma0   = slider_entry(lbl_gamma0_name,   app.lbl_gamma0,   app.sld_gamma0,   23, 22);
app.slider_map.m        = slider_entry(lbl_m_name,        app.lbl_m,        app.sld_m,        26, 25);
app.slider_map.S        = slider_entry(lbl_S_name,        app.lbl_S,        app.sld_S,        29, 28);
app.slider_map.CD       = slider_entry(lbl_CD_name,       app.lbl_CD,       app.sld_CD,       32, 31);
app.slider_map.CL       = slider_entry(lbl_CL_name,       app.lbl_CL,       app.sld_CL,       35, 34);
app.slider_map.sigma    = slider_entry(lbl_sigma_name,    app.lbl_sigma,    app.sld_sigma,    38, 37);

% Action buttons
btn_grid = uigridlayout(ctrl_grid, [1, 2], 'Padding', [0 0 0 0]);
btn_grid.Layout.Row    = 40;
btn_grid.Layout.Column = [1 2];
btn_grid.ColumnWidth   = {'1x', '1x'};

app.btn_run = uibutton(btn_grid, 'Text', 'Run Simulation', ...
    'ButtonPushedFcn', @(~, ~) run_simulation_and_update(fig));
app.btn_reset = uibutton(btn_grid, 'Text', 'Reset Defaults', ...
    'ButtonPushedFcn', @(~, ~) on_reset_clicked(fig));

% Status label
app.lbl_status = uilabel(ctrl_grid, 'Text', 'Ready.', ...
    'HorizontalAlignment', 'center');
app.lbl_status.Layout.Row    = 41;
app.lbl_status.Layout.Column = [1 2];

% Store shared UI state on figure and run initial case
app.defaults        = defaults;
app.cases           = cases;
app.case_idx        = init_idx;
app.last_eval_lines = {};
app.last_eval_key   = [];
app.last_sim        = [];
app.last_metrics    = [];
app.last_N_RUNS     = N_RUNS;
app.last_sigma_P    = sigma_P;
app.last_sigma_g0   = sigma_g0;
app.last_case_cfg   = cases(init_idx);

fig.UserData = app;
load_case(fig, init_idx);

%% Case Registry (Modular Entry Point for Additional Cases)

function cases = define_cases(base_params, apollo7_params, sts5_params)
% Returns selectable simulation cases. Append new structs here to add cases.

    cases = struct( ...
        'id',                {'base', 'apollo7', 'sts5'}, ...
        'label',             {'Base Model', 'Apollo 7', 'STS-5'}, ...
        'params',            {base_params, apollo7_params, sts5_params}, ...
        'has_eval',          {false, true, true}, ...
        'eval_mode',         {'none', 'nominal_cached', 'live_mc'}, ...
        'show_stoch_toggle', {false, true, true}, ...
        'hidden_params',     {{}, {'sigma'}, {}}, ...
        'thermal_mode',      {'capsule', 'capsule', 'sts5_rcc'}, ...
        'm_limits',          {[2000, 10000], [2000, 10000], [50000, 130000]}, ...
        'S_limits',          {[5, 25], [5, 25], [150, 350]}, ...
        'eval_tab_title',    {'', 'Apollo 7 Calibration', 'STS-5 Validation'}, ...
        'eval_func',         {[], @evaluate_apollo7, @evaluate_sts5} ...
    );
end

function lim = survival_limits()
% Typical crew deceleration thresholds [g] for UI evaluation lines & banner.
    lim.sustained = 5;
    lim.emergency = 8;
end

function nasa = sts5_nasa_data()
% Approximate STS-5 flight measurements from NASA-TM-88278 (Fig. 2)
% and NASA N85-16979 (Fig. 19, RCC inner mould line).

    nasa.t_NASA = [0 100 200 300 400 600 800 1000 1200 1400 1600];

    nasa.h_NASA_ft = [400000 350000 295000 253000 242000 ...
                      230000 210000 179000 139000 92000 42000];

    nasa.v_NASA_fts = [24400 24500 24500 24200 23800 ...
                       21600 18700 13600 7500 3200 1000];

    % Convert to km and km/s
    nasa.h_NASA_km  = nasa.h_NASA_ft * 0.3048 / 1000;
    nasa.v_NASA_kms = nasa.v_NASA_fts * 0.3048 / 1000;

    % Approximate RCC inner mould line (IML) flight measurements
    nasa.t_temp_NASA = [150 200 250 300 350 850 900 950 1000 1050 1100];
    nasa.T_NASA_F    = [650 1300 1800 2170 2350 2630 2630 2570 2490 2370 2220];

    % Convert Fahrenheit to Celsius
    nasa.T_NASA_C = (nasa.T_NASA_F - 32) * 5/9;
end

%% UI Helper & Callback Functions

function [sld, lbl_val, lbl_name] = make_slider(parent, row, label_text, limits, init_val, fmt_fcn, fig)
    lbl_name = uilabel(parent, 'Text', label_text);
    lbl_name.Layout.Row    = row;
    lbl_name.Layout.Column = 1;

    lbl_val = uilabel(parent, 'Text', fmt_fcn(init_val), ...
        'HorizontalAlignment', 'right');
    lbl_val.Layout.Row    = row;
    lbl_val.Layout.Column = 2;

    sld = uislider(parent, 'Limits', limits, 'Value', init_val);
    sld.Layout.Row        = row + 1;
    sld.Layout.Column     = [1 2];
    sld.ValueChangingFcn  = @(~, evt) set(lbl_val, 'Text', fmt_fcn(evt.Value));
    sld.ValueChangedFcn   = @(src, ~) on_slider_changed(src, lbl_val, fmt_fcn, fig);
end

function set_slider_limits_and_value(sld, new_limits, new_val)
% Safely updates slider limits and value without out-of-range errors.
    cur_limits = sld.Limits;
    sld.Limits = [min(cur_limits(1), new_limits(1)), max(cur_limits(2), new_limits(2))];
    sld.Value  = new_val;
    sld.Limits = new_limits;
end

function place_legend(ax, handles, labels)
% Places graph legend cleanly below the plot area so curves stay unobstructed.
    lgd = legend(ax, handles, labels, ...
        'Location', 'southoutside', ...
        'Orientation', 'horizontal');
    lgd.Box = 'off';
end

function entry = slider_entry(lbl_name, lbl_val, sld, start_row, gap_row)
    entry.lbl_name = lbl_name;
    entry.lbl_val  = lbl_val;
    entry.sld      = sld;
    entry.rows     = [start_row, start_row + 1];
    entry.gap_row  = gap_row;
end

function set_status(app, msg, state)
% Updates both the bottom control-panel status note and the pinned top bar.
    app.lbl_status.Text     = msg;
    app.lbl_status_top.Text = ['Status: ' msg];

    switch state
        case 'running'
            app.lbl_status_top.BackgroundColor = [1.00, 0.94, 0.80];
            app.lbl_status_top.FontColor       = [0.45, 0.28, 0.00];
        case 'done'
            app.lbl_status_top.BackgroundColor = [0.85, 0.95, 0.85];
            app.lbl_status_top.FontColor       = [0.10, 0.35, 0.10];
        case 'error'
            app.lbl_status_top.BackgroundColor = [0.98, 0.86, 0.86];
            app.lbl_status_top.FontColor       = [0.55, 0.05, 0.05];
        otherwise
            app.lbl_status_top.BackgroundColor = [0.92, 0.94, 0.96];
            app.lbl_status_top.FontColor       = [0.15, 0.20, 0.25];
    end
end

function on_case_changed(src, fig)
    app = fig.UserData;
    idx = find(strcmp({app.cases.id}, src.Value), 1);
    load_case(fig, idx);
end

function on_reset_clicked(fig)
    app = fig.UserData;
    app = sync_controls_from_case(app, app.cases(app.case_idx));
    fig.UserData = app;
    run_simulation_and_update(fig);
end

function on_slider_changed(src, lbl_val, fmt_fcn, fig)
    lbl_val.Text = fmt_fcn(src.Value);
    app = fig.UserData;
    if app.chk_auto.Value
        run_simulation_and_update(fig);
    end
end

function on_checkbox_noise_changed(fig)
    app = fig.UserData;
    case_cfg = app.cases(app.case_idx);
    if case_cfg.show_stoch_toggle
        app.sld_sigmaP.Enable = ternary_enable(app.chk_noiseP.Value);
    else
        app.sld_sigmaP.Enable = 'on';
    end
    app.sld_sigmag0.Enable = ternary_enable(app.chk_noiseg0.Value);
    fig.UserData = app;

    if app.chk_auto.Value
        run_simulation_and_update(fig);
    end
end

function on_survival_toggle(fig)
    app = fig.UserData;
    if ~isempty(app.last_sim)
        update_metrics_plots_and_banner(app);
        update_results_tab(app);
    end
end

function load_case(fig, idx)
    app = fig.UserData;
    app.case_idx      = idx;
    app.last_eval_key = [];
    case_cfg          = app.cases(idx);

    app = sync_controls_from_case(app, case_cfg);
    app = update_control_visibility(app, case_cfg);
    app = update_visible_tabs(app, case_cfg);

    fig.UserData = app;
    run_simulation_and_update(fig);
end

function app = sync_controls_from_case(app, case_cfg)
    p = case_cfg.params;
    d = app.defaults;

    % Stochastic air density is enabled automatically for all cases
    % (toggle checkbox is shown only where show_stoch_toggle = true).
    app.chk_noiseP.Value   = true;
    app.sld_sigmaP.Enable  = 'on';

    app.chk_noiseg0.Value  = (d.sigma_g0 > 0);

    app.sld_N.Value        = d.N_RUNS;
    app.lbl_N.Text         = sprintf('%d', round(d.N_RUNS));

    app.sld_sigmaP.Value   = d.sigma_P * 100;
    app.lbl_sigmaP.Text    = sprintf('%.1f %%', d.sigma_P * 100);

    sig_g0_deg = rad2deg(d.sigma_g0);
    if sig_g0_deg == 0
        sig_g0_deg = 0.15;
    end
    app.sld_sigmag0.Value  = sig_g0_deg;
    app.lbl_sigmag0.Text   = sprintf('%.2f deg', sig_g0_deg);
    app.sld_sigmag0.Enable = ternary_enable(app.chk_noiseg0.Value);

    app.sld_h0.Value       = p.h0 / 1e3;
    app.lbl_h0.Text        = sprintf('%.2f km', p.h0 / 1e3);

    app.sld_v0.Value       = p.v0;
    app.lbl_v0.Text        = sprintf('%.1f m/s', p.v0);

    app.sld_gamma0.Value   = rad2deg(p.gamma0);
    app.lbl_gamma0.Text    = sprintf('%.3f deg', rad2deg(p.gamma0));

    set_slider_limits_and_value(app.sld_m, case_cfg.m_limits, p.m);
    app.lbl_m.Text         = sprintf('%.1f kg', p.m);

    set_slider_limits_and_value(app.sld_S, case_cfg.S_limits, p.S);
    app.lbl_S.Text         = sprintf('%.2f m^2', p.S);

    app.sld_CD.Value       = p.CD;
    app.lbl_CD.Text        = sprintf('%.4f', p.CD);

    app.sld_CL.Value       = p.CL;
    app.lbl_CL.Text        = sprintf('%.4f', p.CL);

    app.sld_sigma.Value    = rad2deg(p.sigma);
    app.lbl_sigma.Text     = sprintf('%.1f deg', rad2deg(p.sigma));
    app.sld_sigma.Enable   = 'on';
end

function app = update_control_visibility(app, case_cfg)
    p = case_cfg.params;
    heights = app.base_row_heights;

    % Show/hide stochastic air-density checkbox (Base Model stays stochastic without checkbox)
    if case_cfg.show_stoch_toggle
        app.chk_noiseP.Visible = 'on';
        heights{4} = 22;
    else
        app.chk_noiseP.Visible = 'off';
        heights{4} = 0;
    end

    % Determine non-editable sliders for this case
    hidden = case_cfg.hidden_params;
    if isfield(p, 'bank_time') && isfield(p, 'bank_angle') && ~any(strcmp(hidden, 'sigma'))
        hidden{end + 1} = 'sigma';
    end

    % Show or hide each slider group (label, numeric readout, slider) and collapse row height
    param_names = fieldnames(app.slider_map);
    for k = 1:numel(param_names)
        name = param_names{k};
        entry = app.slider_map.(name);
        is_hidden = any(strcmp(hidden, name));
        vis = ternary_enable(~is_hidden);
        entry.lbl_name.Visible = vis;
        entry.lbl_val.Visible  = vis;
        entry.sld.Visible      = vis;
        if is_hidden
            heights{entry.rows(1)} = 0;
            heights{entry.rows(2)} = 0;
            if ~isempty(entry.gap_row)
                heights{entry.gap_row} = 0;
            end
        else
            heights{entry.rows(1)} = 18;
            heights{entry.rows(2)} = 40;
            if ~isempty(entry.gap_row)
                heights{entry.gap_row} = app.base_row_heights{entry.gap_row};
            end
        end
    end

    app.ctrl_grid.RowHeight = heights;
end

function state = ternary_enable(flag)
    if flag
        state = 'on';
    else
        state = 'off';
    end
end

function app = update_visible_tabs(app, case_cfg)
    app.tab_eval.Parent    = [];
    app.tab_metrics.Parent = [];
    app.tab_traj.Parent    = [];
    app.tab_results.Parent = [];

    if case_cfg.has_eval
        app.tab_eval.Title  = case_cfg.eval_tab_title;
        app.tab_eval.Parent = app.tg;
    end
    app.tab_metrics.Parent = app.tg;
    app.tab_traj.Parent    = app.tg;
    app.tab_results.Parent = app.tg;

    app.tg.SelectedTab = app.tg.Children(1);
end

function [selected_params, h0, v0, gamma0, N_RUNS, sigma_P, sigma_g0] = read_ui_inputs(app)
    case_cfg = app.cases(app.case_idx);
    selected_params = case_cfg.params;

    selected_params.h0     = app.sld_h0.Value * 1e3;
    selected_params.v0     = app.sld_v0.Value;
    selected_params.gamma0 = deg2rad(app.sld_gamma0.Value);
    selected_params.m      = app.sld_m.Value;
    selected_params.S      = app.sld_S.Value;
    selected_params.CD     = app.sld_CD.Value;
    selected_params.CL     = app.sld_CL.Value;

    if ~(isfield(selected_params, 'bank_time') && isfield(selected_params, 'bank_angle'))
        selected_params.sigma = deg2rad(app.sld_sigma.Value);
    end

    h0     = selected_params.h0;
    v0     = selected_params.v0;
    gamma0 = selected_params.gamma0;

    N_RUNS = round(app.sld_N.Value);

    if case_cfg.show_stoch_toggle && ~app.chk_noiseP.Value
        sigma_P = 0;
    else
        sigma_P = app.sld_sigmaP.Value / 100;
    end

    if app.chk_noiseg0.Value
        sigma_g0 = deg2rad(app.sld_sigmag0.Value);
    else
        sigma_g0 = 0;
    end
end

function run_simulation_and_update(fig)
    app = fig.UserData;
    set_status(app, 'Running simulation...', 'running');
    drawnow('nocallbacks');

    try
        [selected_params, h0, v0, gamma0, N_RUNS, sigma_P, sigma_g0] = read_ui_inputs(app);
        case_cfg = app.cases(app.case_idx);

        sim     = run_monte_carlo(selected_params, h0, v0, gamma0, ...
                                  N_RUNS, sigma_P, sigma_g0, ...
                                  app.defaults.tspan, app.defaults.options);
        metrics = evaluate_metrics(sim, selected_params, N_RUNS, case_cfg);

        if case_cfg.has_eval && ~isempty(case_cfg.eval_func)
            if strcmp(case_cfg.eval_mode, 'nominal_cached')
                % Refresh nominal evaluation tab on case change, N_RUNS, sigma_P, or toggle change
                eval_key = [app.case_idx, N_RUNS, sigma_P];
                if ~isequal(eval_key, app.last_eval_key)
                    sim_for_eval = [];
                    if isequal(selected_params, case_cfg.params) && sigma_g0 == 0
                        sim_for_eval = sim; % Reuse identical run instead of solving twice
                    end
                    app.last_eval_lines = case_cfg.eval_func( ...
                        case_cfg.params, case_cfg.params.h0, case_cfg.params.v0, ...
                        case_cfg.params.gamma0, N_RUNS, sigma_P, ...
                        app.defaults.tspan, app.defaults.options, app.tab_eval, ...
                        sim_for_eval);
                    app.last_eval_key = eval_key;
                end
            else
                % Cached nominal Monte Carlo evaluation (e.g., STS-5)
                eval_key = [app.case_idx, N_RUNS, sigma_P];
                if ~isequal(eval_key, app.last_eval_key)
                    if isequal(selected_params, case_cfg.params) && sigma_g0 == 0
                        sim_for_eval     = sim; % Reuse identical run instead of solving twice
                        metrics_for_eval = metrics;
                    else
                        sim_for_eval = run_monte_carlo(case_cfg.params, ...
                            case_cfg.params.h0, case_cfg.params.v0, ...
                            case_cfg.params.gamma0, N_RUNS, sigma_P, 0, ...
                            app.defaults.tspan, app.defaults.options);
                        metrics_for_eval = evaluate_metrics(sim_for_eval, ...
                            case_cfg.params, N_RUNS, case_cfg);
                    end
                    app.last_eval_lines = case_cfg.eval_func( ...
                        sim_for_eval, metrics_for_eval, N_RUNS, sigma_P, 0, app.tab_eval);
                    app.last_eval_key = eval_key;
                end
            end
        else
            app.last_eval_lines = {};
            app.last_eval_key   = [];
        end

        app.last_sim      = sim;
        app.last_metrics  = metrics;
        app.last_N_RUNS   = N_RUNS;
        app.last_sigma_P  = sigma_P;
        app.last_sigma_g0 = sigma_g0;
        app.last_case_cfg = case_cfg;

        plot_trajectories(app, sim, N_RUNS);
        update_metrics_plots_and_banner(app);
        update_results_tab(app);

        set_status(app, sprintf('Done (%d runs).', N_RUNS), 'done');
    catch ME
        set_status(app, ['Error: ' ME.message], 'error');
        app.txt_results.Value = {'Simulation error:'; ME.message};
    end

    fig.UserData = app;
end

%% Core Simulation, Metrics & Plotting

function sim = run_monte_carlo(selected_params, h0, v0, gamma0, ...
                               N_RUNS, sigma_P, sigma_g0, tspan, options)
    % Preallocate cell arrays to store variable-length trajectories
    t_all      = cell(N_RUNS, 1);
    h_all      = cell(N_RUNS, 1);
    v_all      = cell(N_RUNS, 1);
    gamma_all  = cell(N_RUNS, 1);
    g_load_all = cell(N_RUNS, 1);
    t_end      = zeros(N_RUNS, 1);    % Store total descent time for stats
    P0_all     = zeros(N_RUNS, 1);    % Store stochastic sea-level pressure for metrics

    %% Run Monte Carlo Simulations

    rng(42); % Set random seed for reproducibility

    for run = 1:N_RUNS
        params = selected_params;

        % Sample stochastic pressure multiplier (clamped so pressure stays > 0)
        delta_P = max(-0.5, sigma_P * randn());
        params.P0_stoch = params.P0 * (1 + delta_P);

        % Sample stochastic initial flight-path angle
        gamma0_stoch = gamma0 + sigma_g0 * randn();

        y0 = initial_state(params, h0, v0, gamma0_stoch);

        % Solve ODEs for this realization
        [t, y] = ode45(@(t, y) reentry_odes_stoch(t, y, params), tspan, y0, options);

        t_all{run}      = t;
        h_all{run}      = y(:, 1) / 1e3;
        v_all{run}      = y(:, 2) / 1e3;
        gamma_all{run}  = rad2deg(y(:, 3));
        g_load_all{run} = y(:, 4);

        t_end(run)      = t(end);
        P0_all(run)     = params.P0_stoch;
    end

    sim.t_all      = t_all;
    sim.h_all      = h_all;
    sim.v_all      = v_all;
    sim.gamma_all  = gamma_all;
    sim.g_load_all = g_load_all;
    sim.t_end      = t_end;
    sim.P0_all     = P0_all;
end

function metrics = evaluate_metrics(sim, selected_params, N_RUNS, case_cfg)
    %% Evaluate Temperature & G-Force Metrics

    use_sts5_thermal = strcmp(case_cfg.thermal_mode, 'sts5_rcc');

    if use_sts5_thermal
        % Thermal protection parameters NASA Values STS-5
        Rn       = 1.341;        % Nose radius [m]
        C_heat   = 1.74153e-4;   % Sutton-Graves constant for Earth
        epsilon  = 0.85;         % Heat-shield surface emissivity
        sigma_SB = 5.670374e-8;  % Stefan-Boltzmann constant [W/(m^2 * K^4)]

        % Space shuttle material properties
        rho_RCC = 1580;          % Material density [kg/m^3]
        cp_RCC  = 712;           % Specific heat capacity [J/(kg*K)]
        d_RCC   = 0.00635;       % NASA material thickness assumption [m]

        % Heat capacity per meter squared of space shuttle surface material [J/(m^2*K)]
        C_A = rho_RCC * cp_RCC * d_RCC;

        T_initial = 275;         % NASA initial RCC temperature assumption [K]
        T_max     = 1920;        % Max withstandable temperature stated by NASA [K]

        thermal_options = odeset('RelTol', 1e-8, 'AbsTol', 1e-8, 'MaxStep', 1);
    else
        % Thermal protection & geometry parameters (Apollo/Orion-style blunt capsule)
        Rn       = 2.5;          % Effective nose radius [m]
        C_heat   = 1.7415e-4;    % Empirical convective heating constant [W*s^3 / (m^3.5 * kg^0.5)]
        epsilon  = 0.85;         % Heat-shield surface emissivity [-]
        sigma_SB = 5.670374e-8;  % Stefan-Boltzmann constant [W / (m^2 * K^4)]
        T_max    = [];
    end

    % Preallocate storage for time-series and summary peak metrics
    q_dot_all  = cell(N_RUNS, 1);
    T_wall_all = cell(N_RUNS, 1);

    max_g      = zeros(N_RUNS, 1);  % Peak g-force per run [-]
    max_T_C    = zeros(N_RUNS, 1);  % Peak surface temperature per run [deg C]
    max_q_dot  = zeros(N_RUNS, 1);  % Peak convective heat flux per run [W/cm^2]
    total_Q    = zeros(N_RUNS, 1);  % Integrated total heat load per run [MJ/m^2]

    for run = 1:N_RUNS
        % Convert stored trajectory states back to SI units [m] and [m/s]
        h = sim.h_all{run} * 1e3;
        v = sim.v_all{run} * 1e3;

        % Reconstruct stochastic atmospheric density for this run
        P   = sim.P0_all(run) * exp(-h / selected_params.H);
        rho = P / (selected_params.R_air * selected_params.T_iso);

        % 1. G-load obtained from the fourth ODE
        g_load = sim.g_load_all{run};

        % 2. Incoming heat flux: Sutton-Graves equation [W/m^2] & surface temp [deg C]
        q_dot = C_heat * sqrt(rho / Rn) .* (v.^3);

        if use_sts5_thermal
            % Extract time points from running MC simulation
            t = sim.t_all{run};

            % Precompute PCHIP spline (mathematically identical to interp1(..., 'pchip'))
            q_pp      = pchip(t, q_dot);
            q_in_func = @(tq) ppval(q_pp, tq);

            % Solve surface temperature ODE
            [t_th, T_wall_K] = ode45(@(tq, T_s) surface_temperature_ode( ...
                tq, T_s, q_in_func, epsilon, sigma_SB, C_A), ...
                t, T_initial, thermal_options);

            if numel(t_th) ~= numel(t)
                T_wall_K = interp1(t_th, T_wall_K, t);
            end
        else
            T_wall_K = (q_dot / (epsilon * sigma_SB)).^(0.25);
        end

        % Convert surface temperature from kelvin to celsius
        T_wall_C = T_wall_K - 273.15;

        % Store time-series profiles
        q_dot_all{run}  = q_dot / 1e4;   % Convert W/m^2 to W/cm^2
        T_wall_all{run} = T_wall_C;

        % Record peak and integrated metrics for statistical summary
        max_g(run)     = max(g_load);
        max_T_C(run)   = max(T_wall_C);
        max_q_dot(run) = max(q_dot / 1e4);
        total_Q(run)   = trapz(sim.t_all{run}, q_dot) / 1e6;
    end

    metrics.q_dot_all  = q_dot_all;
    metrics.T_wall_all = T_wall_all;
    metrics.max_g      = max_g;
    metrics.max_T_C    = max_T_C;
    metrics.max_q_dot  = max_q_dot;
    metrics.total_Q    = total_Q;

    if use_sts5_thermal
        metrics.T_max_K   = T_max;
        metrics.T_limit_C = T_max - 273.15;
    else
        metrics.T_max_K   = [];
        metrics.T_limit_C = [];
    end
end

function plot_trajectories(app, sim, N_RUNS)
    %% Plot Stochastic Trajectory Spread

    is_sts5 = strcmp(app.last_case_cfg.id, 'sts5');
    if is_sts5
        nasa = sts5_nasa_data();
    end

    cla(app.ax_h); hold(app.ax_h, 'on');
    h_mc_h = [];
    for run = 1:N_RUNS
        hl = plot(app.ax_h, sim.t_all{run}, sim.h_all{run}, 'Color', [0, 0.447, 0.741, 0.2]);
        if run == 1
            h_mc_h = hl;
        end
    end
    if is_sts5
        p1 = plot(app.ax_h, nasa.t_NASA, nasa.h_NASA_km, 'ko--', 'LineWidth', 1.5, 'MarkerSize', 5);
        place_legend(app.ax_h, [h_mc_h, p1], {'Monte Carlo Runs', 'NASA STS-5 Flight Data'});
    else
        legend(app.ax_h, 'off');
    end
    hold(app.ax_h, 'off');
    ylabel(app.ax_h, 'Altitude (km)');
    title(app.ax_h, sprintf('Stochastic Re-entry Spread (%d Monte Carlo Runs)', N_RUNS));
    grid(app.ax_h, 'on');

    cla(app.ax_v); hold(app.ax_v, 'on');
    h_mc_v = [];
    for run = 1:N_RUNS
        hl = plot(app.ax_v, sim.t_all{run}, sim.v_all{run}, 'Color', [0.85, 0.325, 0.098, 0.2]);
        if run == 1
            h_mc_v = hl;
        end
    end
    if is_sts5
        p2 = plot(app.ax_v, nasa.t_NASA, nasa.v_NASA_kms, 'ks--', 'LineWidth', 1.5, 'MarkerSize', 5);
        place_legend(app.ax_v, [h_mc_v, p2], {'Monte Carlo Runs', 'NASA STS-5 Flight Data'});
    else
        legend(app.ax_v, 'off');
    end
    hold(app.ax_v, 'off');
    ylabel(app.ax_v, 'Velocity (km/s)');
    grid(app.ax_v, 'on');

    cla(app.ax_gamma); hold(app.ax_gamma, 'on');
    for run = 1:N_RUNS
        plot(app.ax_gamma, sim.t_all{run}, sim.gamma_all{run}, 'Color', [0.466, 0.674, 0.188, 0.2]);
    end
    hold(app.ax_gamma, 'off');
    xlabel(app.ax_gamma, 'Time (s)');
    ylabel(app.ax_gamma, 'Flight-Path Angle (deg)');
    grid(app.ax_gamma, 'on');
end

function update_metrics_plots_and_banner(app)
    %% Plot G-Force & Surface Temperature Spread

    sim     = app.last_sim;
    m       = app.last_metrics;
    N_RUNS  = app.last_N_RUNS;
    lim     = survival_limits();
    is_sts5 = strcmp(app.last_case_cfg.thermal_mode, 'sts5_rcc') && ~isempty(m.T_limit_C);

    cla(app.ax_g); hold(app.ax_g, 'on');
    h_mc = [];
    for run = 1:N_RUNS
        h_line = plot(app.ax_g, sim.t_all{run}, sim.g_load_all{run}, ...
                      'Color', [0.494, 0.184, 0.556, 0.2]);
        if run == 1
            h_mc = h_line;
        end
    end

    if app.chk_surv.Value
        h1 = yline(app.ax_g, lim.sustained, '--', ...
            sprintf('Sustained Limit (~%g g)', lim.sustained), ...
            'Color', [0.85, 0.50, 0.0], 'LineWidth', 1.5, ...
            'LabelHorizontalAlignment', 'left');
        h2 = yline(app.ax_g, lim.emergency, '--', ...
            sprintf('Emergency Peak (~%g g)', lim.emergency), ...
            'Color', [0.85, 0.10, 0.10], 'LineWidth', 1.5, ...
            'LabelHorizontalAlignment', 'left');
        place_legend(app.ax_g, [h_mc, h1, h2], ...
            {'Monte Carlo Runs', ...
             sprintf('Sustained Limit (~%g g)', lim.sustained), ...
             sprintf('Emergency Peak (~%g g)', lim.emergency)});
        ylim(app.ax_g, [0, max(max(m.max_g) * 1.15, lim.emergency * 1.2)]);
    else
        legend(app.ax_g, 'off');
        ylim(app.ax_g, 'auto');
    end
    hold(app.ax_g, 'off');
    ylabel(app.ax_g, 'Deceleration (g)');
    title(app.ax_g, sprintf('G-Force and Surface Temperature Profiles (%d Monte Carlo Runs)', N_RUNS));
    grid(app.ax_g, 'on');

    cla(app.ax_T); hold(app.ax_T, 'on');
    h_mc_T = [];
    for run = 1:N_RUNS
        hl = plot(app.ax_T, sim.t_all{run}, m.T_wall_all{run}, 'Color', [0.635, 0.078, 0.184, 0.2]);
        if run == 1
            h_mc_T = hl;
        end
    end
    if is_sts5
        nasa = sts5_nasa_data();
        p3 = plot(app.ax_T, nasa.t_temp_NASA, nasa.T_NASA_C, 'ko', 'LineWidth', 1.5, 'MarkerSize', 5);
        h_lim = yline(app.ax_T, m.T_limit_C, '--', ...
            sprintf('RCC Limit (%.1f °C)', m.T_limit_C), ...
            'Color', [0.85, 0.10, 0.10], 'LineWidth', 1.5, ...
            'LabelHorizontalAlignment', 'left');
        place_legend(app.ax_T, [h_mc_T, p3, h_lim], ...
            {'Monte Carlo Runs', ...
             'NASA STS-5 RCC IML Measurements', ...
             sprintf('RCC Temp Limit (%.1f °C)', m.T_limit_C)});
        t_min_all = min(0, min(cellfun(@min, m.T_wall_all)));
        t_max_all = max([max(m.max_T_C), max(nasa.T_NASA_C), m.T_limit_C]) * 1.08;
        ylim(app.ax_T, [t_min_all, t_max_all]);
    else
        legend(app.ax_T, 'off');
        ylim(app.ax_T, 'auto');
    end
    hold(app.ax_T, 'off');
    xlabel(app.ax_T, 'Time (s)');
    ylabel(app.ax_T, 'Surface Temp (°C)');
    grid(app.ax_T, 'on');

    % Human survival banner
    peak_overall = max(m.max_g);
    n_sust = nnz(m.max_g > lim.sustained);
    n_emer = nnz(m.max_g > lim.emergency);
    if peak_overall <= lim.sustained
        app.lbl_survival.Text = sprintf( ...
            'G-Force Survival Check: PASS — Max peak = %.2f g (all %d runs <= ~%g g sustained limit)', ...
            peak_overall, N_RUNS, lim.sustained);
        app.lbl_survival.BackgroundColor = [0.85, 0.95, 0.85];
        app.lbl_survival.FontColor       = [0.10, 0.35, 0.10];
    elseif peak_overall <= lim.emergency
        app.lbl_survival.Text = sprintf( ...
            'G-Force Survival Check: CAUTION — Max peak = %.2f g (%d/%d runs > ~%g g sustained; all <= ~%g g emergency)', ...
            peak_overall, n_sust, N_RUNS, lim.sustained, lim.emergency);
        app.lbl_survival.BackgroundColor = [1.00, 0.94, 0.80];
        app.lbl_survival.FontColor       = [0.45, 0.28, 0.00];
    else
        app.lbl_survival.Text = sprintf( ...
            'G-Force Survival Check: EXCEEDS LIMIT — Max peak = %.2f g (%d/%d runs > ~%g g emergency peak)', ...
            peak_overall, n_emer, N_RUNS, lim.emergency);
        app.lbl_survival.BackgroundColor = [0.98, 0.86, 0.86];
        app.lbl_survival.FontColor       = [0.55, 0.05, 0.05];
    end
end

function update_results_tab(app)
    m      = app.last_metrics;
    N_RUNS = app.last_N_RUNS;
    lim    = survival_limits();

    lines = {
        sprintf('=== Selected Case: %s ===', app.last_case_cfg.label)
        sprintf('Atmospheric Pressure SD: %.2f %%  |  Entry Angle SD: %.3f deg', ...
                app.last_sigma_P * 100, rad2deg(app.last_sigma_g0))
        ''
        sprintf('=== Monte Carlo Re-entry Evaluation Metrics (%d Runs) ===', N_RUNS)
        sprintf('Peak G-Force:          Mean = %.2f g  | SD = %.2f g  | Range = [%.2f, %.2f] g', ...
                mean(m.max_g), std(m.max_g), min(m.max_g), max(m.max_g))
        sprintf('Peak Surface Temp:     Mean = %.1f C | SD = %.1f C | Range = [%.1f, %.1f] C', ...
                mean(m.max_T_C), std(m.max_T_C), min(m.max_T_C), max(m.max_T_C))
        sprintf('Peak Heat Flux:        Mean = %.1f W/cm^2 | SD = %.1f W/cm^2', ...
                mean(m.max_q_dot), std(m.max_q_dot))
        sprintf('Total Heat Load:       Mean = %.1f MJ/m^2 | SD = %.1f MJ/m^2', ...
                mean(m.total_Q), std(m.total_Q))
        ''
        '=== Human Survival G-Force Check (Monte Carlo Runs) ==='
        sprintf('Sustained limit (~%g g):  %d / %d runs exceed', ...
                lim.sustained, nnz(m.max_g > lim.sustained), N_RUNS)
        sprintf('Emergency peak  (~%g g):  %d / %d runs exceed', ...
                lim.emergency, nnz(m.max_g > lim.emergency), N_RUNS)
    };

    if ~isempty(app.last_eval_lines)
        lines = [lines; {''}; app.last_eval_lines];
    end

    app.txt_results.Value = lines;
end

function eval_lines = evaluate_apollo7(selected_params, h0, v0, gamma0, ...
                                       N_RUNS, sigma_P, tspan, options, ...
                                       tab_eval, sim_eval)
    %% Apollo 7 G-Load Calibration
    % Time zero is entry at 259:53:26 in the NASA SP-4029 Apollo 7 timeline.
    % The CSV contains approximate readings from the actual flight curve.
    delete(tab_eval.Children);

    csv_path = fullfile(fileparts(mfilename('fullpath')), 'apollo7_flight_estimates.csv');
    if ~isfile(csv_path)
        msg = sprintf('Apollo 7 comparison skipped. Missing file %s', csv_path);
        warning('%s', msg);
        g_miss = uigridlayout(tab_eval, [1, 1]);
        uilabel(g_miss, 'Text', msg, 'HorizontalAlignment', 'center', 'WordWrap', 'on');
        eval_lines = {msg};
        return;
    end

    data = readtable(csv_path);
    t_actual = data.time_s;
    g_actual = data.g_load_approx_g;

    % Additional deterministic run, separate from the Monte Carlo sample.
    nominal = selected_params;
    nominal.P0_stoch = nominal.P0;
    y0_nominal = initial_state(nominal, h0, v0, gamma0);
    [t_sim, y_nominal] = ode45(@(t,y) reentry_odes_stoch(t,y,nominal), ...
                              tspan, y0_nominal, options);
    g_sim = y_nominal(:, 4);

    % Restrict comparison to overlapping time interval
    idx = t_actual >= t_sim(1) & t_actual <= t_sim(end);

    assert(nnz(idx) >= 2, 'Insufficient overlap with Apollo 7 flight data.');
    t_actual = t_actual(idx);
    g_actual = g_actual(idx);

    % Interpolate simulated data at NASA timestamps
    g_interp = interp1(t_sim, g_sim, t_actual, 'pchip');

    % Calculate error
    g_error = g_interp - g_actual;

    % Calculate calibration metrics
    RMSE = sqrt(mean(g_error.^2));
    MAE  = mean(abs(g_error));

    % Peak g-load comparison
    peak_actual = 3.33; % (Data taken from NASA's analysis)
    [peak_sim, peak_idx] = max(g_sim);

    peak_error = abs(peak_sim - peak_actual) / peak_actual * 100;

    % Time to peak comparison
    t_peak_actual = 463; % (Hardcoded data taken from NASA's analysis)
    t_peak_sim = t_sim(peak_idx);

    time_error = abs(t_peak_sim - t_peak_actual);
    time_percent_error = time_error/t_peak_actual*100;

    % Optional stochastic air-density runs for visual variation on calibration plots
    if sigma_P > 0
        if isempty(sim_eval)
            sim_eval = run_monte_carlo(selected_params, h0, v0, gamma0, ...
                                       N_RUNS, sigma_P, 0, tspan, options);
        end
    else
        sim_eval = [];
    end

    %% Display Calibration Results

    eval_lines = {
        '=== Apollo 7 G-Load Calibration ==='
        sprintf('Actual Peak G-Load:            %.3f g', peak_actual)
        sprintf('Simulated Peak G-Load:         %.3f g', peak_sim)
        sprintf('Peak Percentage Error:         %.2f %%', peak_error)
        sprintf('Actual Time to Peak:           %.2f s', t_peak_actual)
        sprintf('Simulated Time to Peak:        %.2f s', t_peak_sim)
        sprintf('Time to Peak Error:            %.2f s', time_error)
        sprintf('Time to Peak Percentage Error: %.2f %%', time_percent_error)
        sprintf('RMSE:                          %.4f g', RMSE)
        sprintf('MAE:                           %.4f g', MAE)
    };

    if ~isempty(sim_eval)
        mc_peaks = cellfun(@max, sim_eval.g_load_all);
        eval_lines = [eval_lines; {
            ''
            sprintf('Stochastic Air Density Overlay: Enabled (%d runs, sigma_P = %.1f %%)', ...
                    N_RUNS, sigma_P * 100)
            sprintf('Nominal Model Peak G-Load Spread: Mean = %.3f g | Range = [%.3f, %.3f] g', ...
                    mean(mc_peaks), min(mc_peaks), max(mc_peaks))
            sprintf('95%% CI of Mean Peak G-Load: [%.3f, %.3f] g', ...
                    confidence_interval_95(mc_peaks))
        }];
    else
        eval_lines = [eval_lines; {
            ''
            'Stochastic Air Density Overlay: Disabled (deterministic only)'
        }];
    end

    %% Plot Calibration Results

    eval_grid = uigridlayout(tab_eval, [3, 1]);
    eval_grid.RowHeight = {20, '1x', '1x'};

    if ~isempty(sim_eval)
        subtitle_txt = 'Nominal Apollo 7 model + stochastic air density vs NASA CSV — use "G-Force & Temp" or "Trajectories" for parameter edits.';
    else
        subtitle_txt = 'Nominal (deterministic) Apollo 7 model vs NASA CSV — use "G-Force & Temp" or "Trajectories" for parameter edits.';
    end

    uilabel(eval_grid, 'Text', subtitle_txt, ...
        'FontAngle', 'italic', 'HorizontalAlignment', 'center');

    ax1 = uiaxes(eval_grid);
    hold(ax1, 'on');
    h_mc = [];
    if ~isempty(sim_eval)
        for run = 1:N_RUNS
            h_line = plot(ax1, sim_eval.t_all{run}, sim_eval.g_load_all{run}, ...
                          'Color', [0.2, 0.6, 0.9, 0.2]);
            if run == 1
                h_mc = h_line;
            end
        end
    end
    h_nom = plot(ax1, t_sim, g_sim, 'b-', 'LineWidth', 2);
    h_act = plot(ax1, t_actual, g_actual, 'ro--', 'LineWidth', 1.5, ...
        'MarkerSize', 4);
    hold(ax1, 'off');

    xlabel(ax1, 'Time (s)');
    ylabel(ax1, 'G-Load (g)');
    title(ax1, 'Nominal model vs Apollo 7 G-Load');
    if ~isempty(h_mc)
        place_legend(ax1, [h_nom, h_mc, h_act], ...
            {'Simulated (Nominal)', 'Stochastic Air Density', 'NASA Flight Estimates'});
    else
        place_legend(ax1, [h_nom, h_act], ...
            {'Simulated', 'NASA Flight Estimates'});
    end
    grid(ax1, 'on');

    ax2 = uiaxes(eval_grid);
    hold(ax2, 'on');
    if ~isempty(sim_eval)
        for run = 1:N_RUNS
            t_r = sim_eval.t_all{run};
            g_r = sim_eval.g_load_all{run};
            idx_r = t_actual >= t_r(1) & t_actual <= t_r(end);
            if nnz(idx_r) >= 2
                g_err_r = interp1(t_r, g_r, t_actual(idx_r), 'pchip') - g_actual(idx_r);
                plot(ax2, t_actual(idx_r), g_err_r, 'Color', [0.3, 0.3, 0.3, 0.15]);
            end
        end
    end
    plot(ax2, t_actual, g_error, 'k-', 'LineWidth', 1.5);
    yline(ax2, 0, 'r--');
    hold(ax2, 'off');

    xlabel(ax2, 'Time (s)');
    ylabel(ax2, 'Error (g)');
    title(ax2, sprintf('G-Load Error | RMSE = %.3f g | MAE = %.3f g', ...
        RMSE, MAE));
    grid(ax2, 'on');
end

function eval_lines = evaluate_sts5(sim, metrics, N_RUNS, sigma_P, sigma_g0, tab_eval)
    %% STS-5 - Trajectory and Temperature Validation
    delete(tab_eval.Children);

    nasa = sts5_nasa_data();

    % --- Trajectory Error Analysis ---
    valid_traj = nasa.t_NASA <= min(sim.t_end);
    t_compare  = nasa.t_NASA(valid_traj);
    h_compare  = nasa.h_NASA_km(valid_traj);
    v_compare  = nasa.v_NASA_kms(valid_traj);

    has_traj_overlap = ~isempty(t_compare);
    rmse_h = NaN(N_RUNS, 1);
    rmse_v = NaN(N_RUNS, 1);

    if has_traj_overlap
        for run = 1:N_RUNS
            % Interpolate predicted values at NASA timesteps
            h_pred = interp1(sim.t_all{run}, sim.h_all{run}, t_compare, 'linear');
            v_pred = interp1(sim.t_all{run}, sim.v_all{run}, t_compare, 'linear');

            % Calculate altitude and velocity RMSE
            rmse_h(run) = sqrt(mean((h_pred - h_compare).^2));
            rmse_v(run) = sqrt(mean((v_pred - v_compare).^2));
        end
    end

    % --- Temperature Error Analysis ---
    valid_temp  = nasa.t_temp_NASA <= min(sim.t_end);
    t_compare_T = nasa.t_temp_NASA(valid_temp);
    T_compare   = nasa.T_NASA_C(valid_temp);

    has_temp_overlap = ~isempty(t_compare_T);
    rmse_T      = NaN(N_RUNS, 1);
    peak_T      = zeros(N_RUNS, 1);
    peak_T_time = zeros(N_RUNS, 1);

    for run = 1:N_RUNS
        if has_temp_overlap
            % Interpolate predicted temp values at NASA timesteps
            T_pred = interp1(sim.t_all{run}, metrics.T_wall_all{run}, t_compare_T, 'linear');

            % Calculate temp RMSE
            rmse_T(run) = sqrt(mean((T_pred - T_compare).^2));
        end

        % Find max temp and time of occurrence
        [peak_T(run), idx] = max(metrics.T_wall_all{run});
        peak_T_time(run)   = sim.t_all{run}(idx);
    end

    % Max measured NASA temp
    peak_T_NASA = max(nasa.T_NASA_C);

    % Difference in max temp between our model and NASA
    peak_T_error = mean(peak_T) - peak_T_NASA;

    % Convert RCC temp limit from K to C
    T_limit_C = metrics.T_limit_C;

    % Count num of simulations with temp > limit
    N_exceed = sum(peak_T > T_limit_C);

    % Percentage of simulations where temp > limit
    percent_exceed = 100 * N_exceed / N_RUNS;

    %% Build Validation Results Text

    if has_traj_overlap
        traj_h_line = sprintf('Altitude RMSE: %.3f +/- %.3f km | 95%% CI [%.3f, %.3f]', mean(rmse_h), std(rmse_h), confidence_interval_95(rmse_h));
        traj_v_line = sprintf('Velocity RMSE: %.3f +/- %.3f km/s | 95%% CI [%.3f, %.3f]', mean(rmse_v), std(rmse_v), confidence_interval_95(rmse_v));
        h_title_str = sprintf('STS-5 Altitude vs NASA | RMSE = %.3f +/- %.3f km', mean(rmse_h), std(rmse_h));
        v_title_str = sprintf('STS-5 Velocity vs NASA | RMSE = %.3f +/- %.3f km/s', mean(rmse_v), std(rmse_v));
    else
        traj_h_line = 'Altitude RMSE: N/A (runs ended before first NASA timestamp)';
        traj_v_line = 'Velocity RMSE: N/A (runs ended before first NASA timestamp)';
        h_title_str = 'STS-5 Altitude vs NASA | RMSE = N/A';
        v_title_str = 'STS-5 Velocity vs NASA | RMSE = N/A';
    end

    if has_temp_overlap
        temp_rmse_line = sprintf('Temperature RMSE: %.3f +/- %.3f C | 95%% CI [%.3f, %.3f]', mean(rmse_T), std(rmse_T), confidence_interval_95(rmse_T));
        T_title_str = sprintf('STS-5 RCC Temp vs NASA | RMSE = %.3f +/- %.3f °C | Exceeding Limit: %d/%d (%.2f%%)', ...
                              mean(rmse_T), std(rmse_T), N_exceed, N_RUNS, percent_exceed);
    else
        temp_rmse_line = 'Temperature RMSE: N/A (runs ended before first NASA temp timestamp)';
        T_title_str = sprintf('STS-5 RCC Temp vs NASA | RMSE = N/A | Exceeding Limit: %d/%d (%.2f%%)', ...
                              N_exceed, N_RUNS, percent_exceed);
    end

    eval_lines = {
        '=== STS-5 Model Trajectory Validation ==='
        traj_h_line
        traj_v_line
        ''
        '=== STS-5 Temperature Validation ==='
        temp_rmse_line
        sprintf('Mean predicted peak temperature: %.3f C', mean(peak_T))
        sprintf('95%% CI of mean predicted peak temperature: [%.3f, %.3f] C', confidence_interval_95(peak_T))
        sprintf('Measured NASA peak temperature: %.3f C', peak_T_NASA)
        sprintf('Peak temperature difference: %.3f C', peak_T_error)
        sprintf('Mean time of predicted peak: %.3f s', mean(peak_T_time))
        sprintf('95%% CI of mean time of predicted peak: [%.3f, %.3f] s', confidence_interval_95(peak_T_time))
        sprintf('RCC temperature limit: %.2f C', T_limit_C)
        sprintf('Simulations exceeding temperature limit: %d/%d', N_exceed, N_RUNS)
        sprintf('Percentage exceeding temperature limit: %.2f%%', percent_exceed)
    };

    %% Plot Validation Results

    eval_grid = uigridlayout(tab_eval, [4, 1]);
    eval_grid.RowHeight = {20, '1x', '1x', '1x'};

    if sigma_P > 0 || sigma_g0 > 0
        subtitle_txt = 'Nominal STS-5 model + stochastic air density vs NASA flight data — use "G-Force & Temp" or "Trajectories" for parameter edits.';
    else
        subtitle_txt = 'Nominal (deterministic) STS-5 model vs NASA flight data — use "G-Force & Temp" or "Trajectories" for parameter edits.';
    end

    uilabel(eval_grid, 'Text', subtitle_txt, ...
        'FontAngle', 'italic', 'HorizontalAlignment', 'center');

    ax1 = uiaxes(eval_grid);
    hold(ax1, 'on');
    h_mc1 = [];
    for run = 1:N_RUNS
        hl = plot(ax1, sim.t_all{run}, sim.h_all{run}, 'Color', [0, 0.447, 0.741, 0.2]);
        if run == 1
            h_mc1 = hl;
        end
    end
    p1 = plot(ax1, nasa.t_NASA, nasa.h_NASA_km, 'ko--', 'LineWidth', 1.5, 'MarkerSize', 5);
    hold(ax1, 'off');
    ylabel(ax1, 'Altitude (km)');
    title(ax1, h_title_str);
    place_legend(ax1, [h_mc1, p1], {'Simulated Runs', 'NASA STS-5 Flight Data'});
    grid(ax1, 'on');

    ax2 = uiaxes(eval_grid);
    hold(ax2, 'on');
    h_mc2 = [];
    for run = 1:N_RUNS
        hl = plot(ax2, sim.t_all{run}, sim.v_all{run}, 'Color', [0.85, 0.325, 0.098, 0.2]);
        if run == 1
            h_mc2 = hl;
        end
    end
    p2 = plot(ax2, nasa.t_NASA, nasa.v_NASA_kms, 'ks--', 'LineWidth', 1.5, 'MarkerSize', 5);
    hold(ax2, 'off');
    ylabel(ax2, 'Velocity (km/s)');
    title(ax2, v_title_str);
    place_legend(ax2, [h_mc2, p2], {'Simulated Runs', 'NASA STS-5 Flight Data'});
    grid(ax2, 'on');

    ax3 = uiaxes(eval_grid);
    hold(ax3, 'on');
    h_mc3 = [];
    for run = 1:N_RUNS
        hl = plot(ax3, sim.t_all{run}, metrics.T_wall_all{run}, 'Color', [0.635, 0.078, 0.184, 0.2]);
        if run == 1
            h_mc3 = hl;
        end
    end
    p3 = plot(ax3, nasa.t_temp_NASA, nasa.T_NASA_C, 'ko', 'LineWidth', 1.5, 'MarkerSize', 5);
    h_lim = yline(ax3, T_limit_C, '--', ...
        sprintf('RCC Limit (%.1f °C)', T_limit_C), ...
        'Color', [0.85, 0.10, 0.10], 'LineWidth', 1.5, ...
        'LabelHorizontalAlignment', 'left');
    hold(ax3, 'off');
    xlabel(ax3, 'Time (s)');
    ylabel(ax3, 'Surface Temp (°C)');
    title(ax3, T_title_str);
    place_legend(ax3, [h_mc3, p3, h_lim], ...
        {'Simulated Runs', ...
         'NASA STS-5 RCC IML Measurements', ...
         sprintf('RCC Temp Limit (%.1f °C)', T_limit_C)});
    t_min_all = min(0, min(cellfun(@min, metrics.T_wall_all)));
    t_max_all = max([max(peak_T), peak_T_NASA, T_limit_C]) * 1.08;
    ylim(ax3, [t_min_all, t_max_all]);
    grid(ax3, 'on');
end

%% Functions

function y0 = initial_state(params, h0, v0, gamma0_stoch)
    % Initial atmospheric pressure and density
    P_initial = params.P0_stoch * exp(-h0 / params.H);
    rho_initial = P_initial / (params.R_air * params.T_iso);

    % Initial aerodynamic forces
    D_initial = 0.5 * rho_initial * v0^2 * params.S * params.CD;
    L_initial = 0.5 * rho_initial * v0^2 * params.S * params.CL;

    % Initial g-load
    g_load0 = sqrt(D_initial^2 + L_initial^2) / (params.m * params.g0);

    % Initial state vector
    y0 = [h0; v0; gamma0_stoch; g_load0];
end

function ci = confidence_interval_95(x)
    n      = numel(x);
    b      = betaincinv(0.05, (n - 1) / 2, 0.5);
    t_crit = sqrt((n - 1) * (1 - b) / b);
    ci     = mean(x) + [-1, 1] * t_crit * std(x) / sqrt(n);
end

function dydt = reentry_odes_stoch(t, y, p)
% Evaluates the coupled spacecraft re-entry ODEs
% including the rate of change of g-load.

    h     = y(1);
    v     = y(2);
    gamma = y(3);
    n     = y(4);    % G-load

    % Calculate bank angle at current time
    if isfield(p, 'bank_time') && isfield(p, 'bank_angle')
        sigma = interp1(p.bank_time, p.bank_angle, t, 'linear', 0);
    else
        sigma = p.sigma;
    end

    % Gravitational acceleration
    g = p.g0 * (p.RE / (p.RE + h))^2;

    % Stochastic atmospheric pressure and density
    P   = p.P0_stoch * exp(-h / p.H);
    rho = P / (p.R_air * p.T_iso);

    % Aerodynamic forces
    D = 0.5 * rho * v^2 * p.S * p.CD;
    L = 0.5 * rho * v^2 * p.S * p.CL;

    % ODE 1: Rate of change of altitude
    dh_dt = v * sin(gamma);

    % ODE 2: Rate of change of velocity
    dv_dt = -(D / p.m) - g * sin(gamma);

    % ODE 3: Rate of change of flight-path angle
    dgamma_dt = (L * cos(sigma)) / (p.m * v) ...
          + (v / (p.RE + h) - g / v) * cos(gamma);

    % ODE 4: Rate of change of g-load
    dn_dt = n * ((2 / v) * dv_dt - (1 / p.H) * dh_dt);

    % Return all four derivatives
    dydt = [dh_dt; dv_dt; dgamma_dt; dn_dt];

end

function [value, isterminal, direction] = altitude_event(~, y, h_stop)
% Event function that halts the ODE solver once decreasing altitude reaches h_stop.

    value      = y(1) - h_stop;
    isterminal = 1;
    direction  = -1;
end

%% Shuttle RCC temp function

function dT_dt = surface_temperature_ode(t, T_s, q_in_func, epsilon, sigma_SB, C_A)

    % Incoming heat flux (Sutton-Graves)
    q_in = q_in_func(t);

    % Outgoing heat flux (Stefan-Boltzmann)
    q_out = epsilon * sigma_SB * T_s^4;

    % Rate of change of surface temperature
    dT_dt = (q_in - q_out) / C_A;

end