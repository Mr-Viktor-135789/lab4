%%%Setup
% Параметры лабораторной работы: команда 8.
% DVB-S2: 32APSK, LDPC 5/6, beta = 0.20, пилоты включены.

Source.NumBitsPerFrame = 35 * 188 * 8;
Source.NumTSPacketsPerFrame = 35;

Encoder.isTransparent = false;
Encoder.CodeRate = '5/6';
Encoder.FECFrame = 'normal';

Interleaver.isTransparent = false;

Mapper.isTransparent = false;
Mapper.Type = 'PSK';
Mapper.ModulationType = '32APSK';
Mapper.ModulationOrder = 32;
Mapper.PhaseOffset = 0;
Mapper.SymbolMapping = 'Binary';
Mapper.DecisionMethod = 'Hard decision';

Sig.isTransparent = false;
Sig.Pilots = true;
Sig.MODCOD = 26;
Sig.Beta = 0.20;
Sig.RRCSpan = 10;
Sig.SamplesPerSymbol = 4;

% Параметры синхронизации (Задача 3)
Sig.SyncEnabled = true;
Sig.STORange = [-20, 20];         % Диапазон поиска временной задержки (в символах)
Sig.CFOGrid = -0.05:0.001:0.05;   % Сетка частот для грубого поиска CFO

% Параметры рассинхронизации (Задача 1)
Channel.STO = 3;
Channel.CFO = 0.01;
Channel.AWGN = false;
Channel.VerboseWarnings = false;
Channel.isTransparent = false;

Common.NumWorkers = 1;
Common.SaveDirName = 'Results_Task1_Team8';
Common.SaveFileName = 'Task1_Team8';

% End of Params