classdef Draw
    methods (Static)
        function plotPERvsEbN0(ruler, refCurve)
            if nargin < 2 || isempty(refCurve)
                refCurve = struct( ...
                    'x', [14.18, 14.24, 14.27, 14.28, 14.30, 14.33], ...
                    'y', [1e-01, 5e-03, 1e-03, 1e-04, 1e-05, 1.5e-06], ...
                    'label', '5/6');
            end
            figure('Name', 'PER vs Eb/N0', 'Color', 'w');
            semilogy(ruler.h2dBs, ruler.PER, 'bo-', 'LineWidth', 1.5, 'MarkerSize', 6);
            grid on;
            set(gca, 'YScale', 'log');
            xlim([0, 15]); ylim([1e-8, 1]);
            xlabel('E_b/N_0 (dB)');
            ylabel('PER (по пакетам MPEG-TS)');
            title('DVB-S2 32APSK LDPC 5/6, канал AWGN');
            hold on;
            semilogy(refCurve.x, refCurve.y, 'ks-', 'LineWidth', 1.5, ...
                'MarkerSize', 6, 'MarkerFaceColor', 'k');
            text(refCurve.x(1), refCurve.y(1)*1.5, refCurve.label, ...
                'HorizontalAlignment', 'center', ...
                'BackgroundColor', 'yellow', 'FontWeight', 'bold');
            hold off;
        end

        function plotRxSymbols(rxSymbols, constellation, maxPoints)
            if nargin < 3 || isempty(maxPoints), maxPoints = 5000; end
            count = min(maxPoints, numel(rxSymbols));
            figure('Name', 'Принятые символы', 'Color', 'w');
            plot(real(rxSymbols(1:count)), imag(rxSymbols(1:count)), '.');
            hold on;
            plot(real(constellation), imag(constellation), 'o', 'LineWidth', 1);
            axis equal; grid on;
            xlabel('Синфазная составляющая I');
            ylabel('Квадратурная составляющая Q');
            title('Принятые символы после согласованной фильтрации');
            legend('Принятые символы', 'Идеальные точки 32APSK', 'Location', 'best');
            hold off;
        end

        % === ГРАФИК ДЛЯ STO (Время) ===
        function plotSTO(txSignal, rxSignal, STO)
            offset = 30; % Пропускаем задержку RRC-фильтра
            N = 20;      % Показываем 20 отсчетов (5 символов)
            
            figure('Name', 'Влияние STO (временная область)', 'Color', 'w');
            
            % Берем abs() для отображения модуля (огибающей) сигнала
            stem(offset:offset+N-1, abs(txSignal(offset:offset+N-1)), 'b', ...
                'LineWidth', 1.5, 'DisplayName', 'Tx (без STO)');
            hold on;
            stem(offset:offset+N-1, abs(rxSignal(offset:offset+N-1)), 'r', 'LineStyle', '--', ...
                'LineWidth', 1.5, 'DisplayName', sprintf('Rx (STO=%d)', STO));
            
            grid on;
            xlabel('Номер отсчета (n)'); 
            ylabel('Амплитуда |S|');
            title('Сдвиг сигнала во времени (STO)', 'FontSize', 12);
            legend('Location', 'best');
            hold off;
        end

        % === ГРАФИК ДЛЯ CFO (Только фаза) ===
        function plotCFO(txSignal, rxSignal, CFO, ~)
            figure('Name', 'Влияние CFO (Фаза)', 'Color', 'w');
            
            N = min(1500, numel(txSignal));
            startIdx = 100; % Пропускаем начало, чтобы не мешал STO
            idx = startIdx : (startIdx + N - 1);
            
            % Разность фаз между Rx и Tx
            phaseDiff = unwrap(angle(rxSignal(idx) ./ txSignal(idx)));
            
            plot(idx, phaseDiff, 'm-', 'LineWidth', 1.5);
            grid on;
            xlabel('Номер отсчета (n)'); 
            ylabel('Разность фаз (рад)');
            title(sprintf('Вращение фазы из-за CFO = %.4f', CFO), 'FontSize', 12);
        end
        function plotConstAfterCh(rxSignal, constellation, Sps, STO, CFO, maxPoints, rrcFilter)
            matched = conv(rxSignal, rrcFilter);
            filterDelay = (numel(rrcFilter) - 1) / 2;
            startIdx = 2 * filterDelay + STO + 5 * Sps;
            rxSamples = matched(startIdx : Sps : startIdx + maxPoints * Sps - 1);
            
            figure('Name', 'Созвездие после канала (STO + CFO)', 'Color', 'w');
            plot(real(rxSamples), imag(rxSamples), '.', 'Color', [0.5 0.5 0.5]);
            hold on;
            plot(real(constellation), imag(constellation), 'ro', 'LineWidth', 1.5, 'MarkerSize', 6);
            axis equal; grid on;
            xlabel('I'); ylabel('Q');
            title(sprintf('Символы на выходе канала (CFO=%.3f, STO=%d)', CFO, STO));
            legend('Rx (после фильтра, без синхр.)', 'Идеал', 'Location', 'best');
            hold off;
        end
    end
end