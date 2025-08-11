import React, { useState, useEffect } from "react";
import "./App.css";
import axios from "axios";

const BACKEND_URL = process.env.REACT_APP_BACKEND_URL;
const API = `${BACKEND_URL}/api`;

// Strategy Configuration Component
const StrategyConfigurator = ({ onStrategyCreate, onStrategySelect, strategies, selectedStrategy }) => {
  const [formData, setFormData] = useState({
    name: "",
    initial_lot_size: 0.001,
    profit_target: 2.0,
    loss_threshold: 2.0,
    timeframe: "M1",
    currency_pairs: ["EURUSD"],
    max_trades: 10,
    magic_number: 123456,
    stochastic_settings: {
      k_period: 14,
      d_period: 3,
      slowing: 3,
      method: "SMA",
      price_field: "Low_High"
    }
  });

  const [currencyPairInput, setCurrencyPairInput] = useState("");

  useEffect(() => {
    if (selectedStrategy) {
      setFormData(selectedStrategy);
    }
  }, [selectedStrategy]);

  const handleInputChange = (e) => {
    const { name, value } = e.target;
    if (name.includes('.')) {
      const [parent, child] = name.split('.');
      setFormData(prev => ({
        ...prev,
        [parent]: {
          ...prev[parent],
          [child]: value
        }
      }));
    } else {
      setFormData(prev => ({
        ...prev,
        [name]: value
      }));
    }
  };

  const handleAddCurrencyPair = () => {
    if (currencyPairInput && !formData.currency_pairs.includes(currencyPairInput)) {
      setFormData(prev => ({
        ...prev,
        currency_pairs: [...prev.currency_pairs, currencyPairInput]
      }));
      setCurrencyPairInput("");
    }
  };

  const handleRemoveCurrencyPair = (pairToRemove) => {
    setFormData(prev => ({
      ...prev,
      currency_pairs: prev.currency_pairs.filter(pair => pair !== pairToRemove)
    }));
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    await onStrategyCreate(formData);
  };

  return (
    <div className="bg-white rounded-lg shadow-md p-6 mb-6">
      <h2 className="text-2xl font-bold text-gray-800 mb-4">Strategy Configuration</h2>
      
      {/* Strategy Selection */}
      <div className="mb-4">
        <label className="block text-sm font-medium text-gray-700 mb-2">
          Select Existing Strategy (Optional)
        </label>
        <select 
          onChange={(e) => onStrategySelect(e.target.value)}
          className="w-full px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-2 focus:ring-blue-500"
        >
          <option value="">Create New Strategy</option>
          {strategies.map(strategy => (
            <option key={strategy.id} value={strategy.id}>{strategy.name}</option>
          ))}
        </select>
      </div>

      <form onSubmit={handleSubmit} className="space-y-4">
        {/* Basic Settings */}
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          <div>
            <label className="block text-sm font-medium text-gray-700 mb-2">Strategy Name *</label>
            <input
              type="text"
              name="name"
              value={formData.name}
              onChange={handleInputChange}
              required
              className="w-full px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-2 focus:ring-blue-500"
              placeholder="My Stochastic Strategy"
            />
          </div>
          
          <div>
            <label className="block text-sm font-medium text-gray-700 mb-2">Timeframe</label>
            <select
              name="timeframe"
              value={formData.timeframe}
              onChange={handleInputChange}
              className="w-full px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-2 focus:ring-blue-500"
            >
              <option value="M1">1 Minute</option>
              <option value="M5">5 Minutes</option>
              <option value="M15">15 Minutes</option>
              <option value="M30">30 Minutes</option>
              <option value="H1">1 Hour</option>
              <option value="H4">4 Hours</option>
              <option value="D1">Daily</option>
            </select>
          </div>
        </div>

        {/* Trading Parameters */}
        <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
          <div>
            <label className="block text-sm font-medium text-gray-700 mb-2">Initial Lot Size</label>
            <input
              type="number"
              name="initial_lot_size"
              value={formData.initial_lot_size}
              onChange={handleInputChange}
              step="0.001"
              min="0.001"
              className="w-full px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-2 focus:ring-blue-500"
            />
          </div>

          <div>
            <label className="block text-sm font-medium text-gray-700 mb-2">Profit Target ($)</label>
            <input
              type="number"
              name="profit_target"
              value={formData.profit_target}
              onChange={handleInputChange}
              step="0.1"
              min="0.1"
              className="w-full px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-2 focus:ring-blue-500"
            />
          </div>

          <div>
            <label className="block text-sm font-medium text-gray-700 mb-2">Loss Threshold ($)</label>
            <input
              type="number"
              name="loss_threshold"
              value={formData.loss_threshold}
              onChange={handleInputChange}
              step="0.1"
              min="0.1"
              className="w-full px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-2 focus:ring-blue-500"
            />
          </div>
        </div>

        {/* Advanced Settings */}
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          <div>
            <label className="block text-sm font-medium text-gray-700 mb-2">Max Trades</label>
            <input
              type="number"
              name="max_trades"
              value={formData.max_trades}
              onChange={handleInputChange}
              min="1"
              max="50"
              className="w-full px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-2 focus:ring-blue-500"
            />
          </div>

          <div>
            <label className="block text-sm font-medium text-gray-700 mb-2">Magic Number</label>
            <input
              type="number"
              name="magic_number"
              value={formData.magic_number}
              onChange={handleInputChange}
              min="1"
              className="w-full px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-2 focus:ring-blue-500"
            />
          </div>
        </div>

        {/* Stochastic Settings */}
        <div className="border-t pt-4">
          <h3 className="text-lg font-semibold text-gray-800 mb-3">Stochastic Settings</h3>
          <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
            <div>
              <label className="block text-sm font-medium text-gray-700 mb-2">%K Period</label>
              <input
                type="number"
                name="stochastic_settings.k_period"
                value={formData.stochastic_settings.k_period}
                onChange={handleInputChange}
                min="1"
                max="100"
                className="w-full px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-2 focus:ring-blue-500"
              />
            </div>

            <div>
              <label className="block text-sm font-medium text-gray-700 mb-2">%D Period</label>
              <input
                type="number"
                name="stochastic_settings.d_period"
                value={formData.stochastic_settings.d_period}
                onChange={handleInputChange}
                min="1"
                max="50"
                className="w-full px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-2 focus:ring-blue-500"
              />
            </div>

            <div>
              <label className="block text-sm font-medium text-gray-700 mb-2">Slowing</label>
              <input
                type="number"
                name="stochastic_settings.slowing"
                value={formData.stochastic_settings.slowing}
                onChange={handleInputChange}
                min="1"
                max="20"
                className="w-full px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-2 focus:ring-blue-500"
              />
            </div>
          </div>
        </div>

        {/* Currency Pairs */}
        <div className="border-t pt-4">
          <h3 className="text-lg font-semibold text-gray-800 mb-3">Currency Pairs</h3>
          <div className="flex gap-2 mb-3">
            <input
              type="text"
              value={currencyPairInput}
              onChange={(e) => setCurrencyPairInput(e.target.value.toUpperCase())}
              placeholder="EURUSD"
              className="flex-1 px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-2 focus:ring-blue-500"
            />
            <button
              type="button"
              onClick={handleAddCurrencyPair}
              className="px-4 py-2 bg-green-600 text-white rounded-md hover:bg-green-700 transition-colors"
            >
              Add
            </button>
          </div>
          <div className="flex flex-wrap gap-2">
            {formData.currency_pairs.map(pair => (
              <span key={pair} className="bg-blue-100 text-blue-800 px-3 py-1 rounded-full text-sm">
                {pair}
                <button
                  type="button"
                  onClick={() => handleRemoveCurrencyPair(pair)}
                  className="ml-2 text-blue-600 hover:text-blue-800"
                >
                  ×
                </button>
              </span>
            ))}
          </div>
        </div>

        <div className="pt-4">
          <button
            type="submit"
            className="w-full bg-blue-600 text-white py-3 px-6 rounded-md hover:bg-blue-700 transition-colors font-medium"
          >
            {selectedStrategy ? 'Update Strategy' : 'Create Strategy'}
          </button>
        </div>
      </form>
    </div>
  );
};

// Strategy List Component
const StrategyList = ({ strategies, onStrategySelect, onStrategyDelete, onGenerateEA, onRunBacktest }) => {
  if (!strategies.length) {
    return (
      <div className="bg-white rounded-lg shadow-md p-6">
        <h2 className="text-2xl font-bold text-gray-800 mb-4">Your Strategies</h2>
        <p className="text-gray-600">No strategies created yet. Create your first strategy above!</p>
      </div>
    );
  }

  return (
    <div className="bg-white rounded-lg shadow-md p-6">
      <h2 className="text-2xl font-bold text-gray-800 mb-4">Your Strategies</h2>
      <div className="space-y-4">
        {strategies.map(strategy => (
          <div key={strategy.id} className="border border-gray-200 rounded-lg p-4">
            <div className="flex justify-between items-start mb-3">
              <div>
                <h3 className="text-lg font-semibold text-gray-800">{strategy.name}</h3>
                <p className="text-sm text-gray-600">
                  Created: {new Date(strategy.created_at).toLocaleDateString()}
                </p>
              </div>
              <div className="flex gap-2">
                <button
                  onClick={() => onStrategySelect(strategy)}
                  className="px-3 py-1 bg-blue-600 text-white text-sm rounded hover:bg-blue-700 transition-colors"
                >
                  Edit
                </button>
                <button
                  onClick={() => onStrategyDelete(strategy.id)}
                  className="px-3 py-1 bg-red-600 text-white text-sm rounded hover:bg-red-700 transition-colors"
                >
                  Delete
                </button>
              </div>
            </div>

            <div className="grid grid-cols-2 md:grid-cols-4 gap-4 text-sm mb-4">
              <div>
                <span className="text-gray-600">Lot Size:</span>
                <div className="font-medium">{strategy.initial_lot_size}</div>
              </div>
              <div>
                <span className="text-gray-600">Profit Target:</span>
                <div className="font-medium">${strategy.profit_target}</div>
              </div>
              <div>
                <span className="text-gray-600">Loss Threshold:</span>
                <div className="font-medium">${strategy.loss_threshold}</div>
              </div>
              <div>
                <span className="text-gray-600">Timeframe:</span>
                <div className="font-medium">{strategy.timeframe}</div>
              </div>
            </div>

            <div className="mb-4">
              <span className="text-gray-600 text-sm">Currency Pairs:</span>
              <div className="flex flex-wrap gap-1 mt-1">
                {strategy.currency_pairs.map(pair => (
                  <span key={pair} className="bg-gray-100 text-gray-700 px-2 py-1 rounded text-xs">
                    {pair}
                  </span>
                ))}
              </div>
            </div>

            <div className="flex gap-2">
              <button
                onClick={() => onGenerateEA(strategy.id)}
                className="flex-1 bg-green-600 text-white py-2 px-4 rounded hover:bg-green-700 transition-colors text-sm font-medium"
              >
                Generate & Download EA
              </button>
              <button
                onClick={() => onRunBacktest(strategy.id)}
                className="flex-1 bg-purple-600 text-white py-2 px-4 rounded hover:bg-purple-700 transition-colors text-sm font-medium"
              >
                Run Backtest
              </button>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
};

// Backtesting Results Component
const BacktestResults = ({ results }) => {
  if (!results.length) return null;

  return (
    <div className="bg-white rounded-lg shadow-md p-6 mt-6">
      <h2 className="text-2xl font-bold text-gray-800 mb-4">Latest Backtest Results</h2>
      <div className="space-y-4">
        {results.slice(-3).map(result => (
          <div key={result.id} className="border border-gray-200 rounded-lg p-4">
            <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
              <div>
                <span className="text-gray-600 text-sm">Total Trades:</span>
                <div className="font-medium text-lg">{result.total_trades}</div>
              </div>
              <div>
                <span className="text-gray-600 text-sm">Win Rate:</span>
                <div className="font-medium text-lg text-green-600">{result.win_rate.toFixed(2)}%</div>
              </div>
              <div>
                <span className="text-gray-600 text-sm">Total Profit:</span>
                <div className={`font-medium text-lg ${result.total_profit >= 0 ? 'text-green-600' : 'text-red-600'}`}>
                  ${result.total_profit.toFixed(2)}
                </div>
              </div>
              <div>
                <span className="text-gray-600 text-sm">Profit Factor:</span>
                <div className="font-medium text-lg">{result.profit_factor.toFixed(2)}</div>
              </div>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
};

// Main App Component
const App = () => {
  const [strategies, setStrategies] = useState([]);
  const [selectedStrategy, setSelectedStrategy] = useState(null);
  const [backtestResults, setBacktestResults] = useState([]);
  const [loading, setLoading] = useState(false);
  const [notification, setNotification] = useState("");

  useEffect(() => {
    fetchStrategies();
  }, []);

  const showNotification = (message) => {
    setNotification(message);
    setTimeout(() => setNotification(""), 3000);
  };

  const fetchStrategies = async () => {
    try {
      const response = await axios.get(`${API}/strategies`);
      setStrategies(response.data);
    } catch (error) {
      console.error('Error fetching strategies:', error);
      showNotification("Error fetching strategies");
    }
  };

  const handleStrategyCreate = async (formData) => {
    try {
      setLoading(true);
      const response = selectedStrategy 
        ? await axios.put(`${API}/strategies/${selectedStrategy.id}`, formData)
        : await axios.post(`${API}/strategies`, formData);
      
      await fetchStrategies();
      setSelectedStrategy(null);
      showNotification(selectedStrategy ? "Strategy updated successfully!" : "Strategy created successfully!");
    } catch (error) {
      console.error('Error creating/updating strategy:', error);
      showNotification("Error creating/updating strategy");
    } finally {
      setLoading(false);
    }
  };

  const handleStrategySelect = async (strategyId) => {
    if (!strategyId) {
      setSelectedStrategy(null);
      return;
    }

    const strategy = strategies.find(s => s.id === strategyId);
    if (strategy) {
      setSelectedStrategy(strategy);
    } else {
      try {
        const response = await axios.get(`${API}/strategies/${strategyId}`);
        setSelectedStrategy(response.data);
      } catch (error) {
        console.error('Error fetching strategy:', error);
      }
    }
  };

  const handleStrategyDelete = async (strategyId) => {
    if (!window.confirm('Are you sure you want to delete this strategy?')) return;

    try {
      await axios.delete(`${API}/strategies/${strategyId}`);
      await fetchStrategies();
      if (selectedStrategy?.id === strategyId) {
        setSelectedStrategy(null);
      }
      showNotification("Strategy deleted successfully!");
    } catch (error) {
      console.error('Error deleting strategy:', error);
      showNotification("Error deleting strategy");
    }
  };

  const handleGenerateEA = async (strategyId) => {
    try {
      setLoading(true);
      const response = await axios.get(`${API}/strategies/${strategyId}/download-ea`, {
        responseType: 'blob'
      });
      
      const blob = new Blob([response.data], { type: 'application/octet-stream' });
      const url = window.URL.createObjectURL(blob);
      const link = document.createElement('a');
      link.href = url;
      
      // Get filename from response headers or use default
      const contentDisposition = response.headers['content-disposition'];
      let filename = 'EA_Strategy.mq5';
      if (contentDisposition) {
        const match = contentDisposition.match(/filename="(.+)"/);
        if (match) filename = match[1];
      }
      
      link.download = filename;
      document.body.appendChild(link);
      link.click();
      window.URL.revokeObjectURL(url);
      document.body.removeChild(link);
      
      showNotification("EA file downloaded successfully!");
    } catch (error) {
      console.error('Error generating EA:', error);
      showNotification("Error generating EA file");
    } finally {
      setLoading(false);
    }
  };

  const handleRunBacktest = async (strategyId) => {
    try {
      setLoading(true);
      const response = await axios.post(`${API}/strategies/${strategyId}/backtest`);
      setBacktestResults(prev => [response.data, ...prev]);
      showNotification("Backtest completed successfully!");
    } catch (error) {
      console.error('Error running backtest:', error);
      showNotification("Error running backtest");
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-screen bg-gray-50">
      {/* Header */}
      <div className="bg-white shadow-sm border-b">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
          <div className="flex justify-between items-center py-4">
            <div>
              <h1 className="text-3xl font-bold text-gray-900">MQ5 Expert Advisor Generator</h1>
              <p className="text-gray-600">Create and configure your stochastic trading strategies</p>
            </div>
            <div className="text-sm text-gray-500">
              Strategies: {strategies.length} | Active: {selectedStrategy ? 1 : 0}
            </div>
          </div>
        </div>
      </div>

      {/* Notification */}
      {notification && (
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 mt-4">
          <div className="bg-green-100 border border-green-400 text-green-700 px-4 py-3 rounded">
            {notification}
          </div>
        </div>
      )}

      {/* Loading Overlay */}
      {loading && (
        <div className="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-50">
          <div className="bg-white rounded-lg p-6">
            <div className="flex items-center">
              <div className="animate-spin rounded-full h-8 w-8 border-b-2 border-blue-600 mr-3"></div>
              <span className="text-lg">Processing...</span>
            </div>
          </div>
        </div>
      )}

      {/* Main Content */}
      <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-8">
        <StrategyConfigurator 
          onStrategyCreate={handleStrategyCreate}
          onStrategySelect={handleStrategySelect}
          strategies={strategies}
          selectedStrategy={selectedStrategy}
        />

        <StrategyList 
          strategies={strategies}
          onStrategySelect={setSelectedStrategy}
          onStrategyDelete={handleStrategyDelete}
          onGenerateEA={handleGenerateEA}
          onRunBacktest={handleRunBacktest}
        />

        <BacktestResults results={backtestResults} />
      </div>

      {/* Footer */}
      <footer className="bg-white border-t mt-12">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6">
          <p className="text-center text-gray-600 text-sm">
            MQ5 Expert Advisor Generator - Create professional trading strategies with ease
          </p>
        </div>
      </footer>
    </div>
  );
};

export default App;