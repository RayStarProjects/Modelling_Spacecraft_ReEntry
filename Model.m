clear; clc; close all;

%% Nominal Constants & Spacecraft Parameters

base_params.RE    = 6371e3;      % Earth radius [m]
base_params.g0    = 9.80665;     % Sea-level gravity [m/s^2]
base_params.P0    = 101325;      % Nominal sea-level pressure [Pa]
base_params.T_iso = 250;         % Representative isothermal temp [K]
base_params.R_air = 287.05;      % Specific gas constant for air [J/(kg*K)]
base_params.H     = 7500;        % Scale height [m]

base_params.m     = 5500;        % Spacecraft mass [kg]
base_params.S     = 12.0;        % Cross-sectional area [m^2]
base_params.CD    = 1.35;        % Drag coefficient [-]
base_params.CL    = 0.35;        % Lift coefficient [-]
base_params.sigma = deg2rad(0);  % Bank angle [rad]

%% Nominal Initial Conditions & Monte Carlo Settings

h0     = 120e3;                  % Initial altitude [m]
v0     = 7800;                   % Initial velocity [m/s]
gamma0 = deg2rad(-2.0);          % Initial flight-path angle [rad]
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
t_end     = zeros(N_RUNS, 1);    % Store total descent time for stats
P0_all    = zeros(N_RUNS, 1);    % Store stochastic sea-level pressure for metrics

options = odeset('Events', @(t, y) altitude_event(t, y, h_stop), ...
                 'RelTol', 1e-8, 'AbsTol', 1e-8);

%% Run Monte Carlo Simulations

rng(42); % Set random seed for reproducibility

for run = 1:N_RUNS
    params = base_params;
    
    % Sample stochastic pressure multiplier (clamped so pressure stays > 0)
    delta_P = max(-0.5, sigma_P * randn());
    params.P0_stoch = base_params.P0 * (1 + delta_P);
    
    % Sample stochastic initial flight-path angle
    gamma0_stoch = gamma0 + sigma_g0 * randn();
    y0 = [h0; v0; gamma0_stoch];
    
    % Solve ODEs for this realization
    [t, y] = ode45(@(t, y) reentry_odes_stoch(t, y, params), tspan, y0, options);
    
    t_all{run}     = t;
    h_all{run}     = y(:, 1) / 1e3;
    v_all{run}     = y(:, 2) / 1e3;
    gamma_all{run} = rad2deg(y(:, 3));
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
g_load_all = cell(N_RUNS, 1);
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
    P   = P0_all(run) * exp(-h / base_params.H);
    rho = P / (base_params.R_air * base_params.T_iso);
    
    % Aerodynamic drag and lift forces [N]
    D = 0.5 * rho .* (v.^2) * base_params.S * base_params.CD;
    L = 0.5 * rho .* (v.^2) * base_params.S * base_params.CL;
    
    % 1. Physiological g-force load [-]
    g_load = sqrt(L.^2 + D.^2) / (base_params.m * base_params.g0);
    
    % 2. Stagnation-point convective heat flux [W/m^2] & surface temperature [deg C]
    q_dot    = C_heat * sqrt(rho / Rn) .* (v.^3);
    T_wall_K = (q_dot / (epsilon * sigma_SB)).^(0.25);
    T_wall_C = T_wall_K - 273.15;
    
    % Store time-series profiles
    g_load_all{run} = g_load;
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

%% Functions

function dydt = reentry_odes_stoch(~, y, p)
% Evaluates the coupled 3-DoF spacecraft re-entry ODEs using a perturbed atmospheric pressure model.

    h     = y(1);
    v     = y(2);
    gamma = y(3);

    % Gravitational acceleration
    g = p.g0 * (p.RE / (p.RE + h))^2;
    
    % Stochastic atmospheric pressure -> density via ideal gas law
    P   = p.P0_stoch * exp(-h / p.H);
    rho = P / (p.R_air * p.T_iso);
    
    % Aerodynamic forces
    D = 0.5 * rho * v^2 * p.S * p.CD;
    L = 0.5 * rho * v^2 * p.S * p.CL;

    % Coupled 3-DoF equations of motion
    dh_dt     = v * sin(gamma);
    dv_dt     = -(D / p.m) - g * sin(gamma);
    dgamma_dt = (L * cos(p.sigma)) / (p.m * v) + (v / (p.RE + h) - g / v) * cos(gamma);

    dydt = [dh_dt; dv_dt; dgamma_dt];
end

function [value, isterminal, direction] = altitude_event(~, y, h_stop)
% Event function that halts the ODE solver once decreasing altitude reaches h_stop.

    value      = y(1) - h_stop;
    isterminal = 1;
    direction  = -1;
end