classdef ClassFrame < handle
    % Кадр тракта DVB-S2 + флаги управления STO/CFO/AWGN.

    properties
        % --- данные тракта ---
        TxData
        TxEncData
        TxIntData
        TxModSymbols
        TxSignal

        RxSignal
        RxModSymbols
        RxIntData
        RxEncData
        RxData

        InstChannelParams

        % --- флаги канала ---
        EnableSTO  = true
        EnableCFO  = true
        EnableAWGN = false
    end

    methods
        function obj = ClassFrame(varargin)
            if nargin == 0, return; end
            if mod(numel(varargin), 2) ~= 0
                error('ClassFrame: чётное число аргументов (имя, значение).');
            end
            for k = 1:2:numel(varargin)
                name  = varargin{k};
                value = varargin{k+1};
                switch name
                    case 'STO',  obj.EnableSTO  = logical(value);
                    case 'CFO',  obj.EnableCFO  = logical(value);
                    case 'AWGN', obj.EnableAWGN = logical(value);
                    case {'EnableSTO','EnableCFO','EnableAWGN'}
                        obj.(name) = logical(value);
                    otherwise
                        error('ClassFrame: неизвестное поле "%s".', name);
                end
            end
        end

        function Clear(obj)
            obj.TxData = []; obj.TxEncData = []; obj.TxIntData = [];
            obj.TxModSymbols = []; obj.TxSignal = [];
            obj.RxSignal = []; obj.RxModSymbols = []; obj.RxIntData = [];
            obj.RxEncData = []; obj.RxData = [];
            obj.InstChannelParams = struct();
        end
    end
end