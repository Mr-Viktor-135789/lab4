classdef ClassFERRuler < ClassBERRuler
    properties
        SyncMode   % 'no_sync' | 'sync' | 'both'
        SyncAlg    % хэндл твоего алгоритма оценки (tau, dF)
        SimCfg     % настройки симуляции
        FER_no_sync
        FER_sync
    end

    methods
        function obj = ClassFERRuler(Params, ParamsNum, NumParams, LogLanguage)
            obj@ClassBERRuler(Params, ParamsNum, NumParams, LogLanguage);
            obj.SyncMode  = Params.FER.SyncMode;
            obj.SyncAlg   = Params.FER.SyncAlg;
            obj.SimCfg    = Params.FER.SimCfg;
            obj.FER_no_sync = [];
            obj.FER_sync    = [];
        end

        function isPointFinished = Step(obj, Objs)
            % тут Objs — твои симуляторы, они сами генерят/гоняют кадры
            for k = 1:numel(Objs)
                O = Objs{k};
                while ~O.IsPointFinished()
                    FrameTx = O.GenerateFrame();
                    FrameRx = O.Channel(FrameTx, obj.h2dB);   % канал с расстройкой
                    switch lower(obj.SyncMode)
                        case 'no_sync'
                            S = obj.ProcessFrameNoSync(FrameRx, obj.SimCfg);
                        case 'sync'
                            S = obj.ProcessFrameSync(FrameRx, obj.SimCfg);
                        otherwise
                            error('SyncMode?');
                    end
                    O.Accumulate(S);
                end
            end

            isPointFinished = Step@ClassBERRuler(obj, Objs);

            if isPointFinished
                fer = obj.NumErFrames(end) / max(obj.NumTrFrames(end),1);
                switch lower(obj.SyncMode)
                    case 'no_sync', obj.FER_no_sync(end+1,1) = fer;
                    case 'sync',    obj.FER_sync(end+1,1)    = fer;
                end
            end
        end

        % === СЮДА ВСТАВЛЯЕШЬ СВОЙ ПРИЁМНИК БЕЗ СИНХРОНИЗАЦИИ ===
        function S = ProcessFrameNoSync(~, FrameRx, SimCfg)
            S = struct('NumTrBits',0,'NumTrFrames',0,'NumErBits',0,'NumErFrames',0);
            error('вставь сюда приёмник без синхронизации');
        end

        % === СЮДА ВСТАВЛЯЕШЬ СВОЙ ПРИЁМНИК С СИНХРОНИЗАЦИЕЙ ===
        function S = ProcessFrameSync(obj, FrameRx, SimCfg)
            S = struct('NumTrBits',0,'NumTrFrames',0,'NumErBits',0,'NumErFrames',0);
            % [tauHat, dFHat] = obj.SyncAlg(FrameRx, SimCfg);
            % ... компенсация + демод + декод ...
            error('вставь сюда приёмник с синхронизацией');
        end

        function Saves(obj, Objs, Params)
            Res.h2dBs       = obj.h2dBs;
            Res.NumErBits   = obj.NumErBits;
            Res.NumTrBits   = obj.NumTrBits;
            Res.NumErFrames = obj.NumErFrames;
            Res.NumTrFrames = obj.NumTrFrames;
            Res.FER_no_sync = obj.FER_no_sync;
            Res.FER_sync    = obj.FER_sync;
            save(obj.FullSaveFileName, 'Res', 'Params');
        end
    end
end