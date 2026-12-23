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
% NASA Apollo 7 Mission Report, figures 3-5(d) and 5.16-28
% Time relative to entry at 259:53:26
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
sts5_params.S = 249.91;              % Reference area [m^2]

sts5_params.h0 = 121920;             % Initial altitude [m]
sts5_params.v0 = 7437.1;             % Initial velocity [m/s]

sts5_params.CD = 0.876;              % Drag coefficient
sts5_params.CL = 0.962;              % Lift coefficient

% Initial flight-path angle (sourced from NASA STS-5 trajectory data)
sts5_params.gamma0 = deg2rad(-1.2);

% Modelling assumption: constant bank angle
sts5_params.sigma = deg2rad(60);

%% Select Validation Case

selected_params = apollo7_params;  % Use base_params or sts5_params for other cases.
is_sts5 = isequal(selected_params, sts5_params);

h0     = selected_params.h0;
v0     = selected_params.v0;
gamma0 = selected_params.gamma0;

%% Nominal Initial Conditions & Monte Carlo Settings

h_stop = 10e3;                   % Cutoff altitude [m]
tspan  = [0, 3000];

N_RUNS   = 100;                  % Number of Monte Carlo runs
sigma_P  = 0.12;                 % 12% std dev in atmospheric pressure
sigma_g0 = 0;                    % deg2rad(0.15) = 0.15 deg std dev in entry angle - Set to 0 for no variation

% Preallocate cell arrays to store variable-length trajectories
t_all      = cell(N_RUNS, 1);
h_all      = cell(N_RUNS, 1);
v_all      = cell(N_RUNS, 1);
gamma_all  = cell(N_RUNS, 1);
g_load_all = cell(N_RUNS, 1);
t_end      = zeros(N_RUNS, 1);    % Store total descent time for stats
P0_all     = zeros(N_RUNS, 1);    % Store stochastic sea-level pressure for metrics

options = odeset('Events', @(t, y) altitude_event(t, y, h_stop), ...
                 'RelTol', 1e-8, 'AbsTol', 1e-8, 'MaxStep', 1);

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

%% Plot Stochastic Trajectory Spread

if is_sts5
    nasa = sts5_nasa_data();
end

figure(1); clf;
set(gcf, 'Name', 'Monte Carlo Re-entry Trajectories');

subplot(3, 1, 1); hold on;
for run = 1:N_RUNS
    plot(t_all{run}, h_all{run}, 'Color', [0, 0.447, 0.741, 0.2]);
end
if is_sts5
    plot(nasa.t_NASA, nasa.h_NASA_km, 'ko--', 'LineWidth', 1.5, 'MarkerSize', 5);
    legend('Monte Carlo Runs', 'NASA STS-5 Flight Data', 'Location', 'best');
end
hold off;
ylabel('Altitude (km)');
title(sprintf('Stochastic Re-entry Spread (%d Monte Carlo Runs)', N_RUNS));
grid on;

subplot(3, 1, 2); hold on;
for run = 1:N_RUNS
    plot(t_all{run}, v_all{run}, 'Color', [0.85, 0.325, 0.098, 0.2]);
end
if is_sts5
    plot(nasa.t_NASA, nasa.v_NASA_kms, 'ks--', 'LineWidth', 1.5, 'MarkerSize', 5);
    legend('Monte Carlo Runs', 'NASA STS-5 Flight Data', 'Location', 'best');
end
hold off;
ylabel('Velocity (km/s)');
grid on;

subplot(3, 1, 3); hold on;
for run = 1:N_RUNS
    plot(t_all{run}, gamma_all{run}, 'Color', [0.466, 0.674, 0.188, 0.2]);
end
hold off;
xlabel('Time (s)');
ylabel('Flight-Path Angle (deg)');
grid on;

%% Evaluate Temperature & G-Force Metrics

if is_sts5
    % Thermal protection parameters (NASA STS-5 values)
    Rn       = 1.341;        % Nose radius [m]
    C_heat   = 1.74153e-4;   % Sutton-Graves empirical constant (SI)
    epsilon  = 0.85;         % Heat-shield surface emissivity [-]
    sigma_SB = 5.670374e-8;  % Stefan-Boltzmann constant [W/(m^2 * K^4)]

    % Space shuttle RCC material properties
    rho_RCC = 1580;          % Material density [kg/m^3]
    cp_RCC  = 712;           % Specific heat capacity [J/(kg*K)]
    d_RCC   = 0.00635;       % Material thickness assumption [m]

    % Heat capacity per unit area [J/(m^2*K)]
    C_A = rho_RCC * cp_RCC * d_RCC;

    T_initial = 275;         % Initial RCC temperature assumption [K]
    T_max     = 1920;        % Max withstandable temperature [K]
    T_limit_C = T_max - 273.15;

    thermal_options = odeset('RelTol', 1e-8, 'AbsTol', 1e-8, 'MaxStep', 1);
else
    % Thermal protection & geometry parameters (Apollo/Orion-style blunt capsule)
    Rn       = 2.5;          % Effective nose radius [m]
    C_heat   = 1.7415e-4;    % Sutton-Graves empirical constant (SI)
    epsilon  = 0.85;         % Heat-shield surface emissivity [-]
    sigma_SB = 5.670374e-8;  % Stefan-Boltzmann constant [W/(m^2 * K^4)]
    T_limit_C = [];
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
    h = h_all{run} * 1e3;
    v = v_all{run} * 1e3;

    % Reconstruct stochastic atmospheric density for this run
    P   = P0_all(run) * exp(-h / selected_params.H);
    rho = P / (selected_params.R_air * selected_params.T_iso);

    % 1. G-load obtained from the fourth ODE
    g_load = g_load_all{run};

    % 2. Incoming heat flux: Sutton-Graves equation [W/m^2] & surface temp [deg C]
    q_dot = C_heat * sqrt(rho / Rn) .* (v.^3);

    if is_sts5
        t = t_all{run};
        q_pp      = pchip(t, q_dot);
        q_in_func = @(tq) ppval(q_pp, tq);

        [t_th, T_wall_K] = ode45(@(tq, T_s) surface_temperature_ode( ...
            tq, T_s, q_in_func, epsilon, sigma_SB, C_A), ...
            t, T_initial, thermal_options);

        if numel(t_th) ~= numel(t)
            T_wall_K = interp1(t_th, T_wall_K, t);
        end
    else
        T_wall_K = (q_dot / (epsilon * sigma_SB)).^(0.25);
    end

    T_wall_C = T_wall_K - 273.15;

    % Store time-series profiles
    q_dot_all{run}  = q_dot / 1e4;   % Convert W/m^2 to W/cm^2
    T_wall_all{run} = T_wall_C;

    % Record peak and integrated metrics for statistical summary
    max_g(run)     = max(g_load);
    max_T_C(run)   = max(T_wall_C);
    max_q_dot(run) = max(q_dot / 1e4);
    total_Q(run)   = trapz(t_all{run}, q_dot) / 1e6;
end

%% Output Summary Statistics to Command Window

fprintf('=== Monte Carlo Re-entry Evaluation Metrics (%d Runs) ===\n', N_RUNS);
fprintf('Peak G-Force:          Mean = %.2f g  | SD = %.2f g  | Range = [%.2f, %.2f] g\n', ...
        mean(max_g), std(max_g), min(max_g), max(max_g));
fprintf('Peak Surface Temp:     Mean = %.1f C | SD = %.1f C | Range = [%.1f, %.1f] C\n', ...
        mean(max_T_C), std(max_T_C), min(max_T_C), max(max_T_C));
fprintf('Peak Heat Flux:        Mean = %.1f W/cm^2 | SD = %.1f W/cm^2\n', ...
        mean(max_q_dot), std(max_q_dot));
fprintf('Total Heat Load:       Mean = %.1f MJ/m^2 | SD = %.1f MJ/m^2\n\n', ...
        mean(total_Q), std(total_Q));

%% Plot G-Force & Surface Temperature Spread

figure(2); clf;
set(gcf, 'Name', 'Re-entry Evaluation Metrics: G-Force & Temperature');

subplot(2, 1, 1); hold on;
for run = 1:N_RUNS
    plot(t_all{run}, g_load_all{run}, 'Color', [0.494, 0.184, 0.556, 0.2]);
end
hold off;
ylabel('Deceleration (g)');
title(sprintf('G-Force and Surface Temperature Profiles (%d Monte Carlo Runs)', N_RUNS));
grid on;

subplot(2, 1, 2); hold on;
for run = 1:N_RUNS
    plot(t_all{run}, T_wall_all{run}, 'Color', [0.635, 0.078, 0.184, 0.2]);
end
if is_sts5
    plot(nasa.t_temp_NASA, nasa.T_NASA_C, 'ko', 'LineWidth', 1.5, 'MarkerSize', 5);
    yline(T_limit_C, '--', sprintf('RCC Limit (%.1f °C)', T_limit_C), ...
          'Color', [0.85, 0.10, 0.10], 'LineWidth', 1.5, ...
          'LabelHorizontalAlignment', 'left');
    legend('Monte Carlo Runs', 'NASA STS-5 RCC IML Measurements', ...
           sprintf('RCC Temp Limit (%.1f °C)', T_limit_C), 'Location', 'best');
end
hold off;
xlabel('Time (s)');
ylabel('Surface Temp (°C)');
grid on;

%% Apollo 7 G-Load Calibration
% Time zero is entry at 259:53:26 in the NASA SP-4029 Apollo 7 timeline.
% The CSV contains approximate readings from the actual flight curve.
if isequal(selected_params, apollo7_params)
    csv_path = fullfile(fileparts(mfilename('fullpath')), 'apollo7_flight_estimates.csv');
    if ~isfile(csv_path)
        warning('Apollo 7 comparison skipped. Missing file %s', csv_path);
    else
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
        time_percent_error = time_error / t_peak_actual * 100;

        %% Display Calibration Results

        fprintf('\n=== Apollo 7 G-Load Calibration ===\n');

        fprintf('Actual Peak G-Load:            %.3f g\n', peak_actual);
        fprintf('Simulated Peak G-Load:         %.3f g\n', peak_sim);
        fprintf('Peak Percentage Error:         %.2f %%\n', peak_error);
        fprintf('Actual Time to Peak:           %.2f s\n', t_peak_actual);
        fprintf('Simulated Time to Peak:        %.2f s\n', t_peak_sim);
        fprintf('Time to Peak Error:            %.2f s\n', time_error);
        fprintf('Time to Peak Percentage Error: %.2f %%\n', time_percent_error);
        fprintf('RMSE:                          %.4f g\n', RMSE);
        fprintf('MAE:                           %.4f g\n', MAE);

        %% Plot Calibration Results

        figure(3); clf;
        set(gcf, 'Name', 'Apollo 7 G-Load Calibration');

        subplot(2,1,1);
        plot(t_sim, g_sim, 'b-', 'LineWidth', 2);
        hold on;
        plot(t_actual, g_actual, 'ro--', 'LineWidth', 1.5, 'MarkerSize', 4);
        hold off;
        xlabel('Time (s)');
        ylabel('G-Load (g)');
        title('Nominal model vs Apollo 7 G-Load');
        legend('Simulated', 'NASA Flight Estimates', 'Location', 'best');
        grid on;

        subplot(2,1,2);
        plot(t_actual, g_error, 'k-', 'LineWidth', 1.5);
        hold on;
        yline(0, 'r--');
        hold off;
        xlabel('Time (s)');
        ylabel('Error (g)');
        title(sprintf('G-Load Error | RMSE = %.3f g | MAE = %.3f g', RMSE, MAE));
        grid on;
    end
end

%% STS-5 - Trajectory and Temperature Validation
if is_sts5
    valid_traj = nasa.t_NASA <= min(t_end);
    t_compare  = nasa.t_NASA(valid_traj);
    h_compare  = nasa.h_NASA_km(valid_traj);
    v_compare  = nasa.v_NASA_kms(valid_traj);

    has_traj_overlap = ~isempty(t_compare);
    rmse_h = NaN(N_RUNS, 1);
    rmse_v = NaN(N_RUNS, 1);

    if has_traj_overlap
        for run = 1:N_RUNS
            h_pred = interp1(t_all{run}, h_all{run}, t_compare, 'linear');
            v_pred = interp1(t_all{run}, v_all{run}, t_compare, 'linear');
            rmse_h(run) = sqrt(mean((h_pred - h_compare).^2));
            rmse_v(run) = sqrt(mean((v_pred - v_compare).^2));
        end
    end

    valid_temp  = nasa.t_temp_NASA <= min(t_end);
    t_compare_T = nasa.t_temp_NASA(valid_temp);
    T_compare   = nasa.T_NASA_C(valid_temp);

    has_temp_overlap = ~isempty(t_compare_T);
    rmse_T      = NaN(N_RUNS, 1);
    peak_T      = zeros(N_RUNS, 1);
    peak_T_time = zeros(N_RUNS, 1);

    for run = 1:N_RUNS
        if has_temp_overlap
            T_pred = interp1(t_all{run}, T_wall_all{run}, t_compare_T, 'linear');
            rmse_T(run) = sqrt(mean((T_pred - T_compare).^2));
        end
        [peak_T(run), idx] = max(T_wall_all{run});
        peak_T_time(run)   = t_all{run}(idx);
    end

    peak_T_NASA    = max(nasa.T_NASA_C);
    peak_T_error   = mean(peak_T) - peak_T_NASA;
    N_exceed       = sum(peak_T > T_limit_C);
    percent_exceed = 100 * N_exceed / N_RUNS;

    fprintf('\n=== STS-5 Model Trajectory Validation ===\n');
    if has_traj_overlap
        fprintf('Altitude RMSE: %.3f +/- %.3f km | 95%% CI [%.3f, %.3f]\n', ...
                mean(rmse_h), std(rmse_h), confidence_interval_95(rmse_h));
        fprintf('Velocity RMSE: %.3f +/- %.3f km/s | 95%% CI [%.3f, %.3f]\n', ...
                mean(rmse_v), std(rmse_v), confidence_interval_95(rmse_v));
    else
        fprintf('Altitude RMSE: N/A\nVelocity RMSE: N/A\n');
    end

    fprintf('\n=== STS-5 Temperature Validation ===\n');
    if has_temp_overlap
        fprintf('Temperature RMSE: %.3f +/- %.3f C | 95%% CI [%.3f, %.3f]\n', ...
                mean(rmse_T), std(rmse_T), confidence_interval_95(rmse_T));
    else
        fprintf('Temperature RMSE: N/A\n');
    end
    fprintf('Mean predicted peak temperature: %.3f C\n', mean(peak_T));
    fprintf('Measured NASA peak temperature: %.3f C\n', peak_T_NASA);
    fprintf('Peak temperature difference: %.3f C\n', peak_T_error);
    fprintf('Simulations exceeding temperature limit: %d/%d (%.2f%%)\n', ...
            N_exceed, N_RUNS, percent_exceed);

    figure(4); clf;
    set(gcf, 'Name', 'STS-5 Validation');

    subplot(3, 1, 1); hold on;
    for run = 1:N_RUNS
        plot(t_all{run}, h_all{run}, 'Color', [0, 0.447, 0.741, 0.2]);
    end
    plot(nasa.t_NASA, nasa.h_NASA_km, 'ko--', 'LineWidth', 1.5, 'MarkerSize', 5);
    hold off;
    ylabel('Altitude (km)');
    title('STS-5 Altitude vs NASA');
    grid on;

    subplot(3, 1, 2); hold on;
    for run = 1:N_RUNS
        plot(t_all{run}, v_all{run}, 'Color', [0.85, 0.325, 0.098, 0.2]);
    end
    plot(nasa.t_NASA, nasa.v_NASA_kms, 'ks--', 'LineWidth', 1.5, 'MarkerSize', 5);
    hold off;
    ylabel('Velocity (km/s)');
    title('STS-5 Velocity vs NASA');
    grid on;

    subplot(3, 1, 3); hold on;
    for run = 1:N_RUNS
        plot(t_all{run}, T_wall_all{run}, 'Color', [0.635, 0.078, 0.184, 0.2]);
    end
    plot(nasa.t_temp_NASA, nasa.T_NASA_C, 'ko', 'LineWidth', 1.5, 'MarkerSize', 5);
    yline(T_limit_C, '--', sprintf('RCC Limit (%.1f °C)', T_limit_C), ...
          'Color', [0.85, 0.10, 0.10], 'LineWidth', 1.5);
    hold off;
    xlabel('Time (s)');
    ylabel('Surface Temp (°C)');
    title('STS-5 RCC Temp vs NASA');
    grid on;
end

%% Functions

function nasa = sts5_nasa_data()
    nasa.t_NASA = [0 100 200 300 400 600 800 1000 1200 1400 1600];

    nasa.h_NASA_ft = [400000 350000 295000 253000 242000 ...
                      230000 210000 179000 139000 92000 42000];

    nasa.v_NASA_fts = [24400 24500 24500 24200 23800 ...
                       21600 18700 13600 7500 3200 1000];

    nasa.h_NASA_km  = nasa.h_NASA_ft * 0.3048 / 1000;
    nasa.v_NASA_kms = nasa.v_NASA_fts * 0.3048 / 1000;

    nasa.t_temp_NASA = [150 200 250 300 350 850 900 950 1000 1050 1100];
    nasa.T_NASA_F    = [650 1300 1800 2170 2350 2630 2630 2570 2490 2370 2220];
    nasa.T_NASA_C    = (nasa.T_NASA_F - 32) * 5/9;
end

function ci = confidence_interval_95(x)
    n      = numel(x);
    b      = betaincinv(0.05, (n - 1) / 2, 0.5);
    t_crit = sqrt((n - 1) * (1 - b) / b);
    ci     = mean(x) + [-1, 1] * t_crit * std(x) / sqrt(n);
end

function y0 = initial_state(params, h0, v0, gamma0_stoch)
    P_initial   = params.P0_stoch * exp(-h0 / params.H);
    rho_initial = P_initial / (params.R_air * params.T_iso);

    D_initial = 0.5 * rho_initial * v0^2 * params.S * params.CD;
    L_initial = 0.5 * rho_initial * v0^2 * params.S * params.CL;

    g_load0 = sqrt(D_initial^2 + L_initial^2) / (params.m * params.g0);

    y0 = [h0; v0; gamma0_stoch; g_load0];
end

function dydt = reentry_odes_stoch(t, y, p)
    h     = y(1);
    v     = y(2);
    gamma = y(3);
    n     = y(4);    % G-load

    if isfield(p, 'bank_time') && isfield(p, 'bank_angle')
        sigma = interp1(p.bank_time, p.bank_angle, t, 'linear', 0);
    else
        sigma = p.sigma;
    end

    g = p.g0 * (p.RE / (p.RE + h))^2;

    P   = p.P0_stoch * exp(-h / p.H);
    rho = P / (p.R_air * p.T_iso);

    D = 0.5 * rho * v^2 * p.S * p.CD;
    L = 0.5 * rho * v^2 * p.S * p.CL;

    dh_dt     = v * sin(gamma);
    dv_dt     = -(D / p.m) - g * sin(gamma);
    dgamma_dt = (L * cos(sigma)) / (p.m * v) ...
                + (v / (p.RE + h) - g / v) * cos(gamma);
    dn_dt     = n * ((2 / v) * dv_dt - (1 / p.H) * dh_dt);

    dydt = [dh_dt; dv_dt; dgamma_dt; dn_dt];
end

function [value, isterminal, direction] = altitude_event(~, y, h_stop)
    value      = y(1) - h_stop;
    isterminal = 1;
    direction  = -1;
end

function dT_dt = surface_temperature_ode(t, T_s, q_in_func, epsilon, sigma_SB, C_A)
    q_in  = q_in_func(t);
    q_out = epsilon * sigma_SB * T_s^4;
    dT_dt = (q_in - q_out) / C_A;
end