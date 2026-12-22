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

% Apollo 7 bank angle profile
% NASA Apollo 7 Mission Report, Figure 5.16-28
% Approximate readings from actual roll curve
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

%% Select Validation Case

selected_params = apollo7_params;  % Use base_params for the generic LEO case.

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
t_all     = cell(N_RUNS, 1);
h_all     = cell(N_RUNS, 1);
v_all     = cell(N_RUNS, 1);
gamma_all = cell(N_RUNS, 1);
g_load_all = cell(N_RUNS, 1);
t_end     = zeros(N_RUNS, 1);    % Store total descent time for stats
P0_all    = zeros(N_RUNS, 1);    % Store stochastic sea-level pressure for metrics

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

    t_all{run}     = t;
    h_all{run}     = y(:, 1) / 1e3;
    v_all{run}     = y(:, 2) / 1e3;
    gamma_all{run} = rad2deg(y(:, 3));
    g_load_all{run} = y(:, 4);

    t_end(run)     = t(end);
    P0_all(run)    = params.P0_stoch;
end


%% Plot Stochastic Trajectory Spread

figure(1); clf;
set(gcf, 'Name', 'Monte Carlo Re-entry Trajectories');

subplot(3, 1, 1); hold on;
for run = 1:N_RUNS
    plot(t_all{run}, h_all{run}, 'Color', [0, 0.447, 0.741, 0.2]);
end
hold off;
ylabel('Altitude (km)');
title(sprintf('Stochastic Re-entry Spread (%d Monte Carlo Runs)', N_RUNS));
grid on;

subplot(3, 1, 2); hold on;
for run = 1:N_RUNS
    plot(t_all{run}, v_all{run}, 'Color', [0.85, 0.325, 0.098, 0.2]);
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

% Thermal protection & geometry parameters (Apollo/Orion-style blunt capsule)
Rn       = 2.5;          % Effective nose radius [m]
C_heat   = 1.7415e-4;    % Empirical convective heating constant [W*s^3 / (m^3.5 * kg^0.5)]
epsilon  = 0.85;         % Heat-shield surface emissivity [-]
sigma_SB = 5.670374e-8;  % Stefan-Boltzmann constant [W / (m^2 * K^4)]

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

    % 2. Stagnation-point convective heat flux [W/m^2] & surface temperature [deg C]
    q_dot    = C_heat * sqrt(rho / Rn) .* (v.^3);
    T_wall_K = (q_dot / (epsilon * sigma_SB)).^(0.25);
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
        time_percent_error = time_error/t_peak_actual*100;

        %% Display Calibration Results

        fprintf('\n=== Apollo 7 G-Load Calibration ===\n');

        fprintf('Actual Peak G-Load:            %.3f g\n', peak_actual);
        fprintf('Simulated Peak G-Load:         %.3f g\n', peak_sim);
        fprintf('Peak Percentage Error:         %.2f %%\n', peak_error);
        fprintf('Actual Time to Peak:           %.2f s\n', t_peak_actual);
        fprintf('Simulated Time to Peak:        %.2f s\n', t_peak_sim);
        fprintf('Time to Peak Error:            %.2f s\n', time_error);
        fprintf('Time to Peak Percentage Error: %.2f %%\n', time_percent_error)
        fprintf('RMSE:                          %.4f g\n', RMSE);
        fprintf('MAE:                           %.4f g\n', MAE);

        %% Plot Calibration Results

        figure(3); clf;
        set(gcf, 'Name', 'Apollo 7 G-Load Calibration');

        subplot(2,1,1);

        plot(t_sim, g_sim, 'b-', 'LineWidth', 2);
        hold on;
        plot(t_actual, g_actual, 'ro--', 'LineWidth', 1.5, ...
            'MarkerSize', 4);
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
        title(sprintf('G-Load Error | RMSE = %.3f g | MAE = %.3f g', ...
            RMSE, MAE));
        grid on;
    end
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
