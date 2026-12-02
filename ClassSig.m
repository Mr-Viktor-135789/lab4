classdef ClassSig < handle
    % Формирование и обработка PLFRAME, пилотов и импульсов RRC.
    properties (SetAccess = private)
        isTransparent;
        LogLanguage;
        Sps;
        RRC;
        SofReference;
        StartSamples;
        CFOGrid;
        Sof;
        CfoWipeoff;
        PilotIndices;
        DataIndices;
        Descrambler;
        
        Beta;
        Span;
        Pilots;
        MODCOD;
        Constellation;
        HeaderSymbols;
        PilotSymbol;
        PLRotation;
        DataSymbolsPerFrame;
        BodySymbols;
        FrameSymbols;
        FilterDelay;
        LastHeaderError = NaN;
        LastPilotError = NaN;
        SyncEnabled;
    end

    methods
        function obj = ClassSig(Params, LogLanguage, Constellation)
            Sig = Params.Sig;
            obj.isTransparent = Sig.isTransparent;
            obj.LogLanguage = LogLanguage;
            
            if nargin < 3 || isempty(Constellation)
                Constellation = obj.makeConstellation();
            end
            obj.Constellation = Constellation(:);
            
            % Параметры формирования сигнала
            if isfield(Sig, 'Beta'), obj.Beta = Sig.Beta; else, obj.Beta = 0.20; end
            if isfield(Sig, 'Rolloff'), obj.Beta = Sig.Rolloff; end
            if isfield(Sig, 'RRCSpan'), obj.Span = Sig.RRCSpan; else, obj.Span = 10; end
            if isfield(Sig, 'SamplesPerSymbol'), obj.Sps = Sig.SamplesPerSymbol; else, obj.Sps = Sig.Sps; end
            if isfield(Sig, 'Pilots'), obj.Pilots = Sig.Pilots; else, obj.Pilots = true; end
            if isfield(Sig, 'MODCOD'), obj.MODCOD = Sig.MODCOD; else, obj.MODCOD = 26; end
            
            obj.DataSymbolsPerFrame = 12960;
            obj.BodySymbols = 13248;
            obj.FrameSymbols = 13338;
            obj.PilotSymbol = obj.Constellation(26);
            obj.HeaderSymbols = obj.makePLHeader();
            obj.PLRotation = obj.makePLRotation(obj.BodySymbols);
            
            % --- Параметры синхронизации ---
            if isfield(Sig, 'SyncEnabled'), obj.SyncEnabled = Sig.SyncEnabled; else, obj.SyncEnabled = true; end
            if ~obj.SyncEnabled, return; end
            
            obj.RRC = RRCTaps(obj.Beta, obj.Span, obj.Sps);
            obj.FilterDelay = (numel(obj.RRC) - 1) / 2;
            obj.SofReference = numel(obj.RRC);
            
            if isfield(Sig, 'STORange'), STORange = Sig.STORange; else, STORange = [-20, 20]; end
            if isfield(Sig, 'CFOGrid'), obj.CFOGrid = Sig.CFOGrid(:).'; else, obj.CFOGrid = -0.05:0.002:0.05; end
            
            obj.StartSamples = obj.SofReference + (STORange(1):STORange(2)).';
            
            % Опорный SOF
            SofBits = dec2bin(hex2dec('18D2E82'), 26).' - '0';
            Rotation = repmat([1; 1i], 13, 1) * (1 + 1i) / sqrt(2);
            obj.Sof = (1 - 2*SofBits) .* Rotation;
            m = (0:numel(obj.Sof)-1).';
            obj.CfoWipeoff = exp(-1i*2*pi * m * obj.CFOGrid);
            
            % Индексы пилотов и данных
            NumSlots = 64800 / (5*90);
            NumPilots = floor((NumSlots-1)/16);
            HeaderLength = 90;
            PilotLength = 36;
            PilotStep = 16*90 + PilotLength;
            FirstPilot = HeaderLength + 16*90 + 1;
            obj.PilotIndices = (FirstPilot:FirstPilot+PilotLength-1).' + (0:NumPilots-1)*PilotStep;
            NumSymbols = HeaderLength + NumSlots*90 + NumPilots*PilotLength;
            obj.DataIndices = setdiff((HeaderLength+1:NumSymbols).', obj.PilotIndices(:));
            obj.Descrambler = [ones(HeaderLength,1); PLDescrambler(NumSymbols-HeaderLength)];
        end

        function OutData = StepTx(obj, InData)
            if obj.isTransparent
                OutData = InData;
                return
            end
            data = InData(:);
            if numel(data) ~= obj.DataSymbolsPerFrame
                error('Для PLFRAME 32APSK требуется 12960 информационных символов.');
            end

            % Вставка пилотов
            body = complex(zeros(obj.BodySymbols, 1));
            sourcePos = 1; targetPos = 1;
            for block = 1:9
                body(targetPos:targetPos + 1439) = data(sourcePos:sourcePos + 1439);
                sourcePos = sourcePos + 1440;
                targetPos = targetPos + 1440;
                if obj.Pilots && block < 9
                    body(targetPos:targetPos + 35) = obj.PilotSymbol;
                    targetPos = targetPos + 36;
                end
            end

            % Скремблирование
            body = body .* obj.PLRotation;
            plFrame = [obj.HeaderSymbols; body];

            % Формирование сигнала
            if obj.SyncEnabled
                upsampled = complex(zeros(numel(plFrame) * obj.Sps, 1));
                upsampled(1:obj.Sps:end) = plFrame;
                OutData = conv(upsampled, obj.RRC);
            else
                OutData = plFrame; 
            end
        end

        function [OutData, Sync] = StepRx(obj, InData)
            Sync = [];
            if obj.isTransparent
                OutData = InData;
                return
            end
            
            if ~obj.SyncEnabled
                % Старая логика без синхронизации (на случай выключения)
                matched = conv(InData(:), flipud(obj.makeRRCFilter()));
                first = 2 * obj.FilterDelay + 1;
                last = first + (obj.FrameSymbols - 1) * obj.Sps;
                rxSymbols = matched(first:obj.Sps:last);
                obj.LastHeaderError = max(abs(rxSymbols(1:90) - obj.HeaderSymbols));
                body = rxSymbols(91:end) .* conj(obj.PLRotation);
                data = complex(zeros(obj.DataSymbolsPerFrame, 1));
                sourcePos = 1; targetPos = 1;
                for block = 1:9
                    data(targetPos:targetPos + 1439) = body(sourcePos:sourcePos + 1439);
                    sourcePos = sourcePos + 1440;
                    targetPos = targetPos + 1440;
                    if obj.Pilots && block < 9
                        sourcePos = sourcePos + 36;
                    end
                end
                OutData = data;
                return
            end
            
            if isempty(obj.Sof)
                OutData = InData;
                return
            end

            % Согласованный фильтр
            y = conv(InData(:), obj.RRC);
            NumSymbols = numel(obj.Descrambler);
            LastStart = numel(y) - (NumSymbols-1)*obj.Sps;
            Starts = obj.StartSamples(obj.StartSamples >= 1 & obj.StartSamples <= LastStart);
            if isempty(Starts)
                error('The input must contain one complete team 8 PLFRAME.');
            end

            % 2D-корреляция (поиск SOF и грубого CFO)
            m = 0:numel(obj.Sof)-1;
            Samples = y(Starts + m*obj.Sps);
            C = (Samples .* conj(obj.Sof.')) * obj.CfoWipeoff;
            [~, Peak] = max(abs(C(:)));
            [TimeBin, FreqBin] = ind2sub(size(C), Peak);
            Sync.SofIndex = Starts(TimeBin);
            Sync.STO = Sync.SofIndex - obj.SofReference;
            Sync.CFOCoarse = obj.CFOGrid(FreqBin);
            Sync.PhaseSOF = angle(C(Peak));

            % Извлечение символов с компенсацией CFO
            m = (0:NumSymbols-1).';
            Symbols = y(Sync.SofIndex + m*obj.Sps) .* exp(-1i*(2*pi*Sync.CFOCoarse*m + Sync.PhaseSOF));
            
            obj.LastHeaderError = max(abs(Symbols(1:90) - obj.HeaderSymbols));
            
            Symbols = Symbols .* obj.Descrambler;

            % Уточнение по пилотам
            Pilots = Symbols(obj.PilotIndices);
            Q = Pilots(2:end,:) .* conj(Pilots(1:end-1,:));
            Sync.CFOResidual = angle(mean(Q(:))) / (2*pi);
            Sync.CFO = Sync.CFOCoarse + Sync.CFOResidual;
            Symbols = Symbols .* exp(-1i*2*pi*Sync.CFOResidual*m);

            Pilots = Symbols(obj.PilotIndices(:));
            PilotMean = mean(Pilots);
            Sync.PhasePilot = angle(PilotMean * exp(-1i*pi/4));
            
            % Оценка дисперсии шума
            Sync.Variance = sum(abs(Pilots - PilotMean).^2) / (numel(Pilots)-1);
            
            OutData = Symbols(obj.DataIndices) * exp(-1i*Sync.PhasePilot);
        end
    end

    methods (Access = private)
        function points = makeConstellation(~)
            ring = [2 * ones(1, 8), 3 * ones(1, 8), 2 1 2 1 2 1 2 1, 3 * ones(1, 8)];
            angles = deg2rad([45 75 -45 -75 135 105 -135 -105, 22.5 67.5 -45 -90 135 90 -157.5 -112.5, 15 45 -15 -45 165 135 -165 -135, 0 45 -22.5 -67.5 157.5 112.5 180 -135]);
            g2 = 2.64; g3 = 4.64;
            r1 = sqrt(32 / (4 + 12 * g2^2 + 16 * g3^2));
            radii = zeros(1, 32);
            radii(ring == 1) = r1; radii(ring == 2) = g2 * r1; radii(ring == 3) = g3 * r1;
            points = (radii .* exp(1i * angles)).';
        end

        function symbols = makePLHeader(obj)
            sof = obj.integerToBits(uint32(hex2dec('18D2E82')), 26);
            plsValue = uint32(obj.MODCOD * 4 + double(obj.Pilots));
            b = obj.integerToBits(plsValue, 7);
            rmRows = uint32([hex2dec('55555555'), hex2dec('33333333'), hex2dec('0F0F0F0F'), hex2dec('00FF00FF'), hex2dec('0000FFFF'), hex2dec('FFFFFFFF')]);
            cw = uint32(0);
            for k = 1:6
                if b(k), cw = bitxor(cw, rmRows(k)); end
            end
            w = obj.integerToBits(cw, 32);
            pls = zeros(64, 1, 'uint8');
            pls(1:2:end) = w; pls(2:2:end) = bitxor(w, b(7));
            scramblerText = '0111000110011101100000111100100101010011010000100010110111111010';
            plsScrambler = uint8(scramblerText(:) - '0');
            headerBits = [sof; bitxor(pls, plsScrambler)];
            a = 1 - 2 * double(headerBits);
            inPhase = a; inPhase(2:2:end) = -inPhase(2:2:end);
            quadrature = a;
            index = zeros(90, 1);
            index(inPhase > 0 & quadrature > 0) = 25;
            index(inPhase < 0 & quadrature > 0) = 12;
            index(inPhase < 0 & quadrature < 0) = 31;
            index(inPhase > 0 & quadrature < 0) = 10;
            symbols = obj.Constellation(index + 1);
        end

        function bits = integerToBits(~, value, count)
            bits = zeros(count, 1, 'uint8');
            for k = 1:count
                bits(k) = uint8(bitget(value, count - k + 1));
            end
        end

        function rotation = makePLRotation(~, count)
            period = 2^18 - 1;
            x = zeros(period, 1, 'uint8'); y = zeros(period, 1, 'uint8');
            x(1) = 1; y(1:18) = 1;
            for k = 1:(period - 18)
                x(k + 18) = bitxor(x(k + 7), x(k));
                y(k + 18) = bitxor(bitxor(y(k + 10), y(k + 7)), bitxor(y(k + 5), y(k)));
            end
            index = (0:(count - 1)).';
            index1 = mod(index, period) + 1; index2 = mod(index + 131072, period) + 1;
            z1 = bitxor(x(index1), y(index1)); z2 = bitxor(x(index2), y(index2));
            sequence = double(z1) + 2 * double(z2);
            rotation = exp(1i * pi / 2 * sequence);
        end

        function h = makeRRCFilter(obj)
            h = RRCTaps(obj.Beta, obj.Span, obj.Sps);
        end
    end
end

% --- Вспомогательные функции ---
function h = RRCTaps(Beta, Span, Sps)
    Order = Span*Sps;
    if mod(Order,2) ~= 0, error('RRCSpan * Sps must be even.'); end
    t = (-Order/2:Order/2).'/Sps;
    AtZero = t == 0;
    AtEdge = abs(abs(4*Beta*t) - 1) < 10*eps;
    u = t(~AtZero & ~AtEdge);
    h = zeros(size(t));
    h(~AtZero & ~AtEdge) = (sin(pi*u*(1-Beta)) + 4*Beta*u.*cos(pi*u*(1+Beta))) ./ (pi*u.*(1-(4*Beta*u).^2));
    h(AtZero) = 1 - Beta + 4*Beta/pi;
    if any(AtEdge)
        h(AtEdge) = Beta/sqrt(2)*((1+2/pi)*sin(pi/(4*Beta)) + (1-2/pi)*cos(pi/(4*Beta)));
    end
    h = h / norm(h);
end

function Code = PLDescrambler(Length)
    Shift = 131072;
    x = false(Length+Shift,1); y = false(Length+Shift,1);
    x(1) = true; y(1:18) = true;
    for k = 1:numel(x)-18
        x(k+18) = xor(x(k+7), x(k));
        y(k+18) = xor(xor(y(k+10), y(k+7)), xor(y(k+5), y(k)));
    end
    z = xor(x,y);
    R = 2*double(z(Shift+1:end)) + double(z(1:Length));
    Code = (-1i).^R;
end