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


%% STS-5 Parameters

sts5_params = base_params;

sts5_params.m = 203776 * 0.45359237; % Entry mass [kg]
sts5_params.S = 249.91; % Reference area [m^2]

sts5_params.h0 = 121920;% Initial altitude [m]
sts5_params.v0 = 7500; % Estimated initial velocity [m/s]

sts5_params.CD = 0.876; % Drag coefficient
sts5_params.CL = 0.962; % Lift coefficient

% Initial flight-path angle
% Sourced from NASA's STS-5 trajectory data
sts5_params.gamma0 = deg2rad(-1.2);

% Modelling assumption: constant bank angle
sts5_params.sigma = deg2rad(60);


%% Select Validation Case

selected_params = apollo7_params; % Use base_params for the generic LEO case.
% selected_params = sts5_params;

% Check if sts-5 is selected - required for temperature modelling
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
% Rn       = 2.5;          % Effective nose radius [m]
% C_heat   = 1.7415e-4;    % Empirical convective heating constant [W*s^3 / (m^3.5 * kg^0.5)]
% epsilon  = 0.85;         % Heat-shield surface emissivity [-]
% sigma_SB = 5.670374e-8;  % Stefan-Boltzmann constant [W / (m^2 * K^4)]

% Thermal protection parameters NASA Values STS-5
Rn       = 1.341; % Nose radius [m]
C_heat   = 1.74153e-4; % Sutton-Graves constant for Earth
epsilon  = 0.85; % Heat-shield surface emissivity
sigma_SB = 5.670374e-8; % Stefan-Boltzmann constant [W/(m^2 * K^4)]

% Space shuttle material properties
rho_RCC = 1580; % Material density [kg/m^3]
cp_RCC  = 712; % Specific heat capacity [J/(kg*K)]
d_RCC   = 0.00635; % NASA material thickness assumption[m]

% Heat capacity per meter squared ofspace shuttle surface material [J/(m^2*K)]
C_A = rho_RCC * cp_RCC * d_RCC;

T_initial = 275; % NASA initial RCC temperature assumption [K]
T_max = 1920; % Max withstandable temperature stated by NASA [K]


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
    max_g(run) = max(g_load);


    % 2. Heat flux [W/m^2] & surface temperature [deg C]
    % Run thermal modelling only if STS-5 is selected model
    if ~is_sts5
        continue;
    end
    % Incoming heat flux: Sutton-Graves equation
    q_dot = C_heat * sqrt(rho / Rn) .* (v.^3);

    % Extract time points from running MC simulation
    t = t_all{run};

    % Interpolate incoming heat flux
    q_in_func = @(tq) interp1(t, q_dot, tq, 'pchip');

    % Thermal ODE
    thermal_options = odeset('RelTol', 1e-8, 'AbsTol', 1e-8, 'MaxStep', 1);

    % Solve surface temperature ODE
    [~, T_wall_K] = ode45(@(t, T_s) surface_temperature_ode( ...
        t, T_s, q_in_func, epsilon, sigma_SB, C_A), ...
        t, T_initial, thermal_options);

    % Convert surface temperature from kelvin to celsius
    T_wall_C = T_wall_K - 273.15;

    % Store time-series values for surface temp and heat flux
    q_dot_all{run}  = q_dot / 1e4; % Convert W/m^2 to W/cm^2
    T_wall_all{run} = T_wall_C;


    % Record peak and integrated metrics for statistical summary
    max_T_C(run)   = max(T_wall_C);
    max_q_dot(run) = max(q_dot / 1e4);
    total_Q(run)   = trapz(t_all{run}, q_dot) / 1e6;
end

%% Output Summary Statistics to Command Window

fprintf('=== Monte Carlo Re-entry Evaluation Metrics (%d Runs) ===\n', N_RUNS);
fprintf('Peak G-Force:          Mean = %.2f g  | SD = %.2f g  | Range = [%.2f, %.2f] g\n', ...
        mean(max_g), std(max_g), min(max_g), max(max_g));

% Ouput temperature results only if STS-5 selected
if is_sts5
    fprintf('Peak Surface Temp:     Mean = %.1f C | SD = %.1f C | Range = [%.1f, %.1f] C\n', ...
            mean(max_T_C), std(max_T_C), min(max_T_C), max(max_T_C));
    fprintf('Peak Heat Flux:        Mean = %.1f W/cm^2 | SD = %.1f W/cm^2\n', ...
            mean(max_q_dot), std(max_q_dot));
    fprintf('Total Heat Load:       Mean = %.1f MJ/m^2 | SD = %.1f MJ/m^2\n\n', ...
            mean(total_Q), std(total_Q));
end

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

% Provide thermal plot onyl if STS-5 selected
if is_sts5
    subplot(2, 1, 2); hold on;
    for run = 1:N_RUNS
        plot(t_all{run}, T_wall_all{run}, 'Color', [0.635, 0.078, 0.184, 0.2]);
    end
    hold off;
    xlabel('Time (s)');
    ylabel('Surface Temp (°C)');
    grid on;
end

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

        %% Display Calibration Results

        fprintf('\n=== Apollo 7 G-Load Calibration ===\n');

        fprintf('Actual Peak G-Load:      %.3f g\n', peak_actual);
        fprintf('Simulated Peak G-Load:   %.3f g\n', peak_sim);
        fprintf('Peak Percentage Error:   %.2f %%\n', peak_error);
        fprintf('Actual Time to Peak:     %.2f s\n', t_peak_actual);
        fprintf('Simulated Time to Peak:  %.2f s\n', t_peak_sim);
        fprintf('Time to Peak Error:      %.2f s\n', time_error);
        fprintf('RMSE:                    %.4f g\n', RMSE);
        fprintf('MAE:                     %.4f g\n', MAE);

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

%% STS-5 - Trajectory and Temperature Modelling

% Approximate data extracted from measured flight profiles
% Source: Figure 2 from NASA-TM-88278

t_NASA = [0 100 200 300 400 600 800 1000 1200 1400 1600];

h_NASA_ft = [400000 350000 295000 253000 242000 ...
             230000 210000 179000 139000 92000 42000];

v_NASA_fts = [24400 24500 24500 24200 23800 ...
              21600 18700 13600 7500 3200 1000];

% Convert to km and km/s
h_NASA_km = h_NASA_ft * 0.3048 / 1000;
v_NASA_kms = v_NASA_fts * 0.3048 / 1000;

% Check if STS-5 is selected model
if isequal(selected_params, sts5_params)

    figure(1);

    % Compare our altitude model with NASA's
    subplot(3, 1, 1);
    hold on;
    p1 = plot(t_NASA, h_NASA_km, 'ko--', 'LineWidth', 1.5, 'MarkerSize', 5);
    legend(p1, 'NASA STS-5 Flight Data');
    hold off;

    % Compare our velocity model with NASA's
    subplot(3, 1, 2);
    hold on;
    p2 = plot(t_NASA, v_NASA_kms, 'ks--', 'LineWidth', 1.5, 'MarkerSize', 5);
    legend(p2, 'NASA STS-5 Flight Data');
    hold off;

end


% STS-5 Trajectory Error Analysis
% Check if STS-5 is selected model
if isequal(selected_params, sts5_params)

    rmse_h = zeros(N_RUNS, 1);
    rmse_v = zeros(N_RUNS, 1);

    % Only compare timesteps included in NASA dataset
    valid = t_NASA <= min(t_end);
    t_compare = t_NASA(valid);
    h_compare = h_NASA_km(valid);
    v_compare = v_NASA_kms(valid);

    for run = 1:N_RUNS

        % Interpolate predicted values at NASA timesteps
        h_pred = interp1(t_all{run}, h_all{run}, t_compare, 'linear');
        v_pred = interp1(t_all{run}, v_all{run}, t_compare, 'linear');

        % Calculate altitude and velocity RMSE 
        rmse_h(run) = sqrt(mean((h_pred - h_compare).^2));
        rmse_v(run) = sqrt(mean((v_pred - v_compare).^2));

    end

    % Display results
    fprintf('\nSTS-5 Model Trajectory Validation\n');
    fprintf('Altitude RMSE: %.3f +/- %.3f km\n', mean(rmse_h), std(rmse_h));
    fprintf('Velocity RMSE: %.3f +/- %.3f km/s\n', mean(rmse_v), std(rmse_v));

end



% STS-5 Temperature Validation
% Approximate RCC inner mould line (IML) flight measurements
% Source: Figure 19 from NASA N85-16979

t_temp_NASA = [150 200 250 300 350 850 900 950 1000 1050 1100];

T_NASA_F = [650 1300 1800 2170 2350 2630 2630 2570 2490 2370 2220];

% Convert Fahrenheit to Celsius
T_NASA_C = (T_NASA_F - 32) * 5/9;

% Check if selected model is STS-5
if isequal(selected_params, sts5_params)

    figure(2);
    subplot(2, 1, 2);
    hold on;

    p3 = plot(t_temp_NASA, T_NASA_C, 'ko', 'LineWidth', 1.5, 'MarkerSize', 5);
    legend(p3, 'NASA STS-5 RCC IML Measurements');

    hold off;

end

% STS-5 Temperature Error Analysis
% Check if selected model is STS-5
if isequal(selected_params, sts5_params)

    rmse_T = zeros(N_RUNS, 1);
    peak_T = zeros(N_RUNS, 1);
    peak_T_time = zeros(N_RUNS, 1);

    % Only compare timesteps included in NASA dataset
    valid = t_temp_NASA <= min(t_end);

    t_compare_T = t_temp_NASA(valid);
    T_compare = T_NASA_C(valid);

    for run = 1:N_RUNS

        % Interpolate predicted temp values at NASA timesteps
        T_pred = interp1(t_all{run}, T_wall_all{run}, t_compare_T, 'linear');

        % Calculate temp RMSE
        rmse_T(run) = sqrt(mean((T_pred - T_compare).^2));

        % Find max temp and time of occurence
        [peak_T(run), idx] = max(T_wall_all{run});
        peak_T_time(run) = t_all{run}(idx);

    end

    % Max measured NASA temp
    peak_T_NASA = max(T_NASA_C);

    % Difference in max temp between our model and NASA
    peak_T_error = mean(peak_T) - peak_T_NASA;

    % Print model results
    fprintf('\nSTS-5 Temperature Validation\n');
    fprintf('Temperature RMSE: %.3f +/- %.3f C\n', mean(rmse_T), std(rmse_T));
    fprintf('Mean predicted peak temperature: %.3f C\n', mean(peak_T));
    fprintf('Measured NASA peak temperature: %.3f C\n', peak_T_NASA);
    fprintf('Peak temperature difference: %.3f C\n', peak_T_error);
    fprintf('Mean time of predicted peak: %.3f s\n', mean(peak_T_time));

    % Convert RCC temp limit from K to C
    T_limit_C = T_max - 273.15;
    
    % Count num of simulations with temp > limit
    N_exceed = sum(peak_T > T_limit_C);
    
    % Percentage of simulations where temp > limit
    percent_exceed = 100 * N_exceed / N_RUNS;
    
    % Return model results
    fprintf('RCC temperature limit: %.2f C\n', T_limit_C);
    fprintf('Simulations exceeding temperature limit: %d/%d\n', N_exceed, N_RUNS);
    fprintf('Percentage exceeding temperature limit: %.2f%%\n', percent_exceed);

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


%% Shuttle RCC temp function

function dT_dt = surface_temperature_ode(t, T_s, q_in_func, epsilon, sigma_SB, C_A)

    % Incoming heat flux (Sutton-Graves)
    q_in = q_in_func(t);

    % Outgoing heat flux (Stefan-Boltzmann)
    q_out = epsilon * sigma_SB * T_s^4;

    % Rate of change of surface temperature
    dT_dt = (q_in - q_out) / C_A;

end
