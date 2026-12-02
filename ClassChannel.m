classdef ClassChannel < handle
    properties (SetAccess = private)
        isTransparent;
        LogLanguage;
        STO;
        CFO;
        AWGN;
        VerboseWarnings;
    end
    properties (SetAccess = private)
        Ps;
        Pb;
        Pbd;
        Rate;
        SamplesPerSymbol;
    end
    methods
        function obj = ClassChannel(Params, Objs, LogLanguage)
            Channel = Params.Channel;
            obj.isTransparent = Channel.isTransparent;
            obj.LogLanguage = LogLanguage;

            if isfield(Channel, 'STO')
                obj.STO = Channel.STO;
            else
                obj.STO = 0;
            end

            if isfield(Channel, 'CFO')
                obj.CFO = Channel.CFO;
            else
                obj.CFO = 0;
            end

            if isfield(Channel, 'AWGN')
                obj.AWGN = Channel.AWGN;
            else
                obj.AWGN = true;
            end

            if isfield(Channel, 'VerboseWarnings')
                obj.VerboseWarnings = Channel.VerboseWarnings;
            else
                obj.VerboseWarnings = false;
            end

            Const = Objs.Mapper.Constellation;
            obj.Ps = mean(abs(Const).^2);
            obj.Pb = obj.Ps / Objs.Mapper.log2M;
            obj.SamplesPerSymbol = Objs.Sig.SamplesPerSymbol;

            if isfield(Params, 'Encoder') && isfield(Params.Encoder, 'CodeRate')
                r = Params.Encoder.CodeRate;
                if ischar(r)
                    parts = strsplit(r, '/');
                    obj.Rate = str2double(parts{1}) / str2double(parts{2});
                else
                    obj.Rate = r;
                end
            else
                obj.Rate = 5/6;
            end

            obj.Pbd = obj.Pb / obj.Rate;
        end

        function [OutData, InstChannelParams] = Step(obj, InData, h2dB, Frame)
            % Frame опционален: если не передан — используются значения из Params
            if nargin < 4 || isempty(Frame)
                enSTO  = true;
                enCFO  = true;
                enAWGN = obj.AWGN;
            else
                enSTO  = Frame.EnableSTO;
                enCFO  = Frame.EnableCFO;
                enAWGN = Frame.EnableAWGN;
            end
        
            InstChannelParams.Variance = 0;
            InstChannelParams.Sigma    = 0;
        
            if obj.isTransparent
                OutData = InData;
                return
            end
        
            % ШАГ 1: Временная рассинхронизация (STO)
            if enSTO && obj.STO > 0
                x_sto = [zeros(obj.STO, 1, 'like', InData); InData];
            else
                x_sto = InData;
            end
        
            % ШАГ 2: Частотная рассинхронизация (CFO)
            if enCFO && obj.CFO ~= 0
                n = (0:length(x_sto)-1).';
                x_cfo = x_sto .* exp(1j * 2 * pi * obj.CFO * n / obj.SamplesPerSymbol);
            else
                x_cfo = x_sto;
            end
        
            % ШАГ 3: Добавление шума AWGN (опционально)
            if enAWGN && ~isinf(h2dB)
                N0 = obj.Ps * 10^(-h2dB/10);
                Sigma = sqrt(N0 / 2);
                InstChannelParams.Variance = N0;
                InstChannelParams.Sigma    = Sigma;
        
                Noise = Sigma * (randn(size(x_cfo)) + 1j*randn(size(x_cfo)));
                OutData = x_cfo + Noise;
            else
                OutData = x_cfo;
            end
        end
    end
end