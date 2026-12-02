function Main
    clc;
    close all;
    rng(8, 'twister');
    tab_STO = []; tab_STO_est = [];
    tab_CFO = []; tab_CFO_coarse = []; tab_CFO_est = [];
    tab_Var = [];


    %% ФЛАГИ УПРАВЛЕНИЯ РАСЧЁТОМ
    flags   = struct('AWGNless', 1, 'WithAWGN', 1, 'recalcPER', 0);
    flagser = struct('FER', 1, 'BER', 1, 'PER', 0);

    %% ЗАГРУЗКА И ПОИСК ФАЙЛОВ
    projectFolder = fileparts(mfilename('fullpath'));
    if isempty(projectFolder), projectFolder = pwd; end
    addpath(projectFolder);
    previousFolder = pwd;
    folderGuard = onCleanup(@() cd(previousFolder));
    cd(projectFolder);

    fprintf('Лабораторная работа DVB-S2 | задача 1 | команда 8\n');
    fprintf('32APSK | LDPC 5/6 | beta = 0,20 | пилоты включены\n');
    fprintf('Исследование влияния STO и CFO на прием\n\n');

    parameterSets = ReadSetup('Russian');
    if numel(parameterSets) ~= 1
        error('Для этой лабораторной должен быть задан ровно один набор параметров в Setup.m.');
    end
    Params = SetParams(parameterSets{1}, 1, 'Russian');
    Params = CalcAndCheckParams(Params, 'Russian');

    outFolder = fullfile(projectFolder, 'Results_Task1_Team8');
    if ~exist(outFolder, 'dir'), mkdir(outFolder); end

    %% СПИСОК АКТИВНЫХ ЗАДАЧ
    tasks = {};
    if flags.AWGNless,  tasks{end+1} = 'AWGNless'; end
    if flags.WithAWGN,  tasks{end+1} = 'WithAWGN'; end
    if flagser.FER,     tasks{end+1} = 'FER';      end
    if flagser.BER,     tasks{end+1} = 'BER';      end
    if flagser.PER,     tasks{end+1} = 'PER';      end

    fprintf('Активные задачи: %s\n\n', strjoin(tasks, ', '));

    %% ЦИКЛ ПО ЗАДАЧАМ
    for iTask = 1:numel(tasks)
        switch tasks{iTask}

            %% ЧАСТЬ 1: канал без шума (STO/CFO)
            case 'AWGNless'
                fprintf('--- ЧАСТЬ 1: канал с STO и CFO (без шума AWGN) ---\n');


                STO_vals = [0; 3; 7; 11; 15];
                CFO_vals = [0; -0.02; -0.01; 0.01; 0.02];
                for k = 1:numel(STO_vals)
                    Params.Channel.STO = STO_vals(k);
                    Params.Channel.CFO = CFO_vals(k);

                    Frame = ClassFrame('STO', 1, 'CFO', 1, 'AWGN', 0);
    
    
                    Objs.Source      = ClassSource(Params, 'Russian');
                    Objs.Encoder     = ClassEncoder(Params, 'Russian');
                    Objs.Interleaver = ClassInterleaver(Params, 'Russian');
                    Objs.Mapper      = ClassMapper(Params, 'Russian');
                    Objs.Sig         = ClassSig(Params, 'Russian', Objs.Mapper.Constellation);
                    Objs.Channel     = ClassChannel(Params, Objs, 'Russian');
                    Objs.Stat        = ClassStat('Russian');
    
                    Frame.TxData       = Objs.Source.Step();
                    Frame.TxEncData    = Objs.Encoder.StepTx(Frame.TxData);
                    Frame.TxIntData    = Objs.Interleaver.StepTx(Frame.TxEncData);
                    Frame.TxModSymbols = Objs.Mapper.StepTx(Frame.TxIntData);
                    Frame.TxSignal     = Objs.Sig.StepTx(Frame.TxModSymbols);
    
                    [Frame.RxSignal, Frame.InstChannelParams] = Objs.Channel.Step(Frame.TxSignal, inf, Frame);
    
                    % 1. Извлекаем символы и результаты синхронизации
                    [Frame.RxModSymbols, Sync] = Objs.Sig.StepRx(Frame.RxSignal);
    
                    % 2. Подставляем оцененную по пилотам дисперсию шума для демодулятора
                    if ~isempty(Sync)
                        Frame.InstChannelParams.Variance = max(Sync.Variance, eps);
                        
                        % (Опционально) Выводим в консоль, как сработала синхронизация
                        if strcmp(tasks{iTask}, 'AWGNless') || strcmp(tasks{iTask}, 'WithAWGN')
                            fprintf('  [Sync] Оценка STO = %d, Оценка CFO = %.4f, Дисперсия = %.4g\n', ...
                                Sync.STO, Sync.CFO, Sync.Variance);
                        end
                    end
    
                    % 3. Демодуляция с обновленной дисперсией
                    Frame.RxIntData = Objs.Mapper.StepRx(Frame.RxModSymbols, Frame.InstChannelParams);
    
    
    
                    Frame.RxEncData    = Objs.Interleaver.StepRx(Frame.RxIntData);
                    Frame.RxData       = Objs.Encoder.StepRx(Frame.RxEncData);
    
                    Objs.Stat.Step(Frame);
                    stats = struct();
                    stats.Team               = 8;
                    stats.Modulation         = '32APSK';
                    stats.MODCOD             = 26;
                    stats.LDPC               = '5/6';
                    stats.RollOff            = 0.20;
                    stats.Pilots             = true;
                    stats.STO                = Params.Channel.STO;
                    stats.CFO                = Params.Channel.CFO;
                    stats.AWGN               = Params.Channel.AWGN;
                    stats.TransmittedPackets = Objs.Stat.NumTrPackets;
                    stats.RecoveredPackets   = Objs.Stat.NumTrPackets - Objs.Stat.NumErPackets;
                    stats.BitErrors          = Objs.Stat.NumErBits;
                    stats.ByteErrors         = Objs.Stat.NumErBytes;
                    stats.PacketErrors       = Objs.Stat.NumErPackets;
                    stats.PER                = stats.PacketErrors / max(stats.TransmittedPackets, 1);
                    stats.DemapperBitErrors  = sum(Frame.TxIntData ~= Frame.RxIntData);
                    stats.BBHeaderCRC        = Objs.Encoder.LastBBHeaderValid;
                    stats.BCHCheck           = Objs.Encoder.LastBCHValid;
                    stats.LDPCCheck          = Objs.Encoder.LastLDPCValid;
                    stats.PacketCRC          = Objs.Encoder.LastPacketCRCValid;
                    stats.PLHeaderMaxError   = Objs.Sig.LastHeaderError;
                    stats.PilotMaxError      = Objs.Sig.LastPilotError;
    
                    txPackets     = Frame.TxData;
                    rxPackets     = Frame.RxData;
                    txSignal      = Frame.TxSignal;
                    rxSignal      = Frame.RxSignal;
                    rxSymbols     = Frame.RxModSymbols;
                    constellation = Objs.Mapper.Constellation;
    
                    save(fullfile(outFolder, 'Результаты_задача1_STO_CFO.mat'), ...
                        'Params', 'stats', 'txPackets', 'rxPackets', 'txSignal', ...
                        'rxSignal', 'rxSymbols', 'constellation');
    
                    writeReport(fullfile(outFolder, 'Отчет_задача1.txt'), stats);

                    if k==4, Draw.plotRxSymbols(rxSymbols, constellation); 
                    Draw.plotConstAfterCh(rxSignal, constellation, Params.Sig.SamplesPerSymbol, stats.STO, stats.CFO, 5000, Objs.Sig.RRC);
                     % Вызов новых графиков для STO и CFO
                    Draw.plotSTO(txSignal, rxSignal, stats.STO);
                    Draw.plotCFO(txSignal, rxSignal, stats.CFO, Params.Sig.SamplesPerSymbol);
                    end
                    
                    fprintf('РЕЗУЛЬТАТ ЗАДАЧИ 1\n');
                    fprintf('  STO = %d отсчетов\n', stats.STO);
                    fprintf('  CFO = %.4f\n', stats.CFO);
                    fprintf('Передано пакетов MPEG-TS      : %d\n', stats.TransmittedPackets);
                    fprintf('Восстановлено пакетов MPEG-TS : %d\n', stats.RecoveredPackets);
                    fprintf('Ошибки бит / байт / пакетов   : %d / %d / %d\n', ...
                        stats.BitErrors, stats.ByteErrors, stats.PacketErrors);
                    fprintf('PER                           : %.6g\n', stats.PER);
                    fprintf('CRC BBHEADER / BCH / LDPC / TS: %s / %s / %s / %s\n', ...
                        passFail(stats.BBHeaderCRC), passFail(stats.BCHCheck), ...
                        passFail(stats.LDPCCheck), passFail(stats.PacketCRC));
                    fprintf('Проверка PLHEADER: %.6g | пилотов: %.6g\n', ...
                        stats.PLHeaderMaxError, stats.PilotMaxError);
                    fprintf('\n');
    
                    if ~isempty(Sync)
                        tab_STO(end+1, 1)       = stats.STO;
                        tab_STO_est(end+1, 1)   = Sync.STO;
                        tab_CFO(end+1, 1)       = stats.CFO;
                        tab_CFO_coarse(end+1, 1)= Sync.CFOCoarse;
                        tab_CFO_est(end+1, 1)   = Sync.CFO;
                        tab_Var(end+1, 1)       = Sync.Variance;
                    end
        end
            %% ЧАСТЬ 2: канал с шумом AWGN (STO/CFO/AWGN)
            case 'WithAWGN'
                fprintf('--- ЧАСТЬ 2: канал AWGN (STO/CFO/AWGN) ---\n');

                Frame = ClassFrame('STO', 1, 'CFO', 1, 'AWGN', 1);

                Objs.Source      = ClassSource(Params, 'Russian');
                Objs.Encoder     = ClassEncoder(Params, 'Russian');
                Objs.Interleaver = ClassInterleaver(Params, 'Russian');
                Objs.Mapper      = ClassMapper(Params, 'Russian');
                Objs.Sig         = ClassSig(Params, 'Russian', Objs.Mapper.Constellation);
                Objs.Channel     = ClassChannel(Params, Objs, 'Russian');
                Objs.Stat        = ClassStat('Russian');

                Frame.TxData       = Objs.Source.Step();
                Frame.TxEncData    = Objs.Encoder.StepTx(Frame.TxData);
                Frame.TxIntData    = Objs.Interleaver.StepTx(Frame.TxEncData);
                Frame.TxModSymbols = Objs.Mapper.StepTx(Frame.TxIntData);
                Frame.TxSignal     = Objs.Sig.StepTx(Frame.TxModSymbols);

                h2dB = 14.0;
                [Frame.RxSignal, Frame.InstChannelParams] = Objs.Channel.Step(Frame.TxSignal, h2dB, Frame);

                [Frame.RxModSymbols, Sync] = Objs.Sig.StepRx(Frame.RxSignal);
                %%
                % Используем оценку дисперсии по пилотам
                if ~isempty(Sync)
                    Frame.InstChannelParams.Variance = max(Sync.Variance, eps);
                    fprintf('  [Sync] Оценка STO = %d, Оценка CFO = %.4f, Дисперсия = %.4g\n', ...
                            Sync.STO, Sync.CFO, Sync.Variance);
                end
                
                Frame.RxIntData    = Objs.Mapper.StepRx(Frame.RxModSymbols, Frame.InstChannelParams);
                %%
                Frame.RxEncData    = Objs.Interleaver.StepRx(Frame.RxIntData);
                Frame.RxData       = Objs.Encoder.StepRx(Frame.RxEncData);

                Objs.Stat.Step(Frame);

                stats2 = struct();
                stats2.h2dB              = h2dB;
                stats2.STO               = Params.Channel.STO;
                stats2.CFO               = Params.Channel.CFO;
                stats2.TransmittedPackets = Objs.Stat.NumTrPackets;
                stats2.RecoveredPackets  = Objs.Stat.NumTrPackets - Objs.Stat.NumErPackets;
                stats2.BitErrors         = Objs.Stat.NumErBits;
                stats2.ByteErrors        = Objs.Stat.NumErBytes;
                stats2.PacketErrors      = Objs.Stat.NumErPackets;
                stats2.PER               = stats2.PacketErrors / max(stats2.TransmittedPackets, 1);

                save(fullfile(outFolder, 'Результаты_задача2_AWGN.mat'), ...
                    'Params', 'stats2');

                fprintf('  h2dB = %.2f dB\n', h2dB);
                fprintf('  STO = %d, CFO = %.4f\n', stats2.STO, stats2.CFO);
                fprintf('Передано пакетов : %d\n', stats2.TransmittedPackets);
                fprintf('Ошибок бит/пакетов: %d / %d\n', stats2.BitErrors, stats2.PacketErrors);
                fprintf('PER               : %.6g\n\n', stats2.PER);

            %% ЧАСТЬ 3: кривая FER
            case 'FER'
                fprintf('--- ЧАСТЬ 3: кривая FER ---\n');
                % TODO: реализация кривой FER
                fprintf('(не реализовано)\n\n');

            %% ЧАСТЬ 3b: кривая BER
            case 'BER'
                fprintf('--- ЧАСТЬ 3b: кривая BER ---\n');
                % TODO: реализация кривой BER
                fprintf('(не реализовано)\n\n');

            %% ЧАСТЬ 4: кривая PER в канале с АБГШ
            case 'PER'
                perFileFull = fullfile(outFolder, 'PER_curve.mat');
                ruler = [];

                if flags.recalcPER
                    fprintf('--- ЧАСТЬ 4: канал AWGN, кривая PER (пересчёт) ---\n');

                    ParamsAWGN = Params;
                    ParamsAWGN.Channel.isTransparent = false;
                    ParamsAWGN.Channel.Type = 'AWGN';
                    ParamsAWGN.BER.h2dBInit       = 14.0;
                    ParamsAWGN.BER.h2dBInitStep   = 0.05;
                    ParamsAWGN.BER.h2dBMax        = 14.2;
                    ParamsAWGN.BER.MinNumErFrames = 5;
                    ParamsAWGN.BER.MaxNumTrFrames = 20000;

                    ruler = ClassPERRuler(ParamsAWGN, 'Russian');
                    ruler.Run(ParamsAWGN, 'Russian');

                    savePERResults(perFileFull, ParamsAWGN, ruler);
                    fprintf('Кривая PER сохранена: %s\n', perFileFull);
                else
                    fprintf('--- ЧАСТЬ 4: загрузка ранее сохранённой кривой PER ---\n');
                    S = load(perFileFull);
                    ruler = S.ruler;
                    fprintf('Загружено точек: %d\n', numel(ruler.h2dBs));
                end
                
                Draw.plotPERvsEbN0(ruler);

            %% Неизвестная задача
            otherwise
                error('Неизвестная задача: %s', tasks{iTask});

        end
    end
    % Строим и выводим итоговую таблицу оценок
    if ~isempty(tab_STO)
        disp('--- ТАБЛИЦА ОЦЕНОК СИНХРОНИЗАЦИИ ---');
        T = table(tab_STO, tab_STO_est, tab_CFO, tab_CFO_coarse, tab_CFO_est, tab_Var, ...
            'VariableNames', {'STO', 'STOEstimate', 'CFO', 'CFOCoarse', 'CFOEstimate', 'NoiseVariance'});
        disp(T);
    end
    fprintf('\nГотово. Результаты в папке %s\n', outFolder);
end

%% Вспомогательные функции отчёта
function writeReport(fileName, stats)
    fid = fopen(fileName, 'w', 'n', 'UTF-8');
    if fid < 0, error('Не удалось создать текстовый отчёт.'); end
    guard = onCleanup(@() fclose(fid));

    fprintf(fid, 'Лабораторная работа: приём сигналов DVB-S2 в канале с АБГШ\n');
    fprintf(fid, 'Задача 1. Команда 8.\n\n');
    fprintf(fid, 'Модуляция: %s\n', stats.Modulation);
    fprintf(fid, 'MODCOD: %d\n', stats.MODCOD);
    fprintf(fid, 'Скорость LDPC: %s\n', stats.LDPC);
    fprintf(fid, 'Коэффициент скругления спектра: %.2f\n', stats.RollOff);
    fprintf(fid, 'Пилоты: включены\n\n');

    fprintf(fid, 'STO: %d отсчетов\n', stats.STO);
    fprintf(fid, 'CFO: %.4f\n', stats.CFO);
    fprintf(fid, 'AWGN: %s\n\n', bool2str(stats.AWGN, 'включен', 'отключен'));

    fprintf(fid, 'Передано пакетов: %d\n', stats.TransmittedPackets);
    fprintf(fid, 'Восстановлено пакетов: %d\n', stats.RecoveredPackets);
    fprintf(fid, 'Ошибок бит: %d\nОшибок байт: %d\nОшибок пакетов: %d\n', ...
        stats.BitErrors, stats.ByteErrors, stats.PacketErrors);
    fprintf(fid, 'PER: %.12g\n\n', stats.PER);

    fprintf(fid, 'CRC BBHEADER: %s\nBCH: %s\nLDPC: %s\nCRC-маркеры TS: %s\n', ...
        passFail(stats.BBHeaderCRC), passFail(stats.BCHCheck), ...
        passFail(stats.LDPCCheck), passFail(stats.PacketCRC));
    fprintf(fid, 'Максимальная ошибка символов PLHEADER: %.8g\n', stats.PLHeaderMaxError);
    fprintf(fid, 'Максимальная ошибка пилотов: %.8g\n', stats.PilotMaxError);
end

function str = bool2str(val, trueStr, falseStr)
    if val, str = trueStr; else, str = falseStr; end
end

function value = passFail(condition)
    if condition, value = 'ПРОЙДЕНО'; else, value = 'ОШИБКА'; end
end

%% Сохранение результатов расчёта PER
function savePERResults(fileName, ParamsAWGN, ruler)
    h2dBs   = ruler.h2dBs;
    PER     = ruler.PER;
    savedAt = datestr(now, 'yyyy-mm-dd HH:MM:SS'); %#ok<DATST,TNOW1>
    save(fileName, 'ParamsAWGN', 'ruler', 'h2dBs', 'PER', 'savedAt', '-v7.3');
end