from fastapi import FastAPI, APIRouter, HTTPException
from fastapi.responses import FileResponse, Response
from dotenv import load_dotenv
from starlette.middleware.cors import CORSMiddleware
from motor.motor_asyncio import AsyncIOMotorClient
import os
import logging
from pathlib import Path
from pydantic import BaseModel, Field
from typing import List, Optional, Dict, Any
import uuid
from datetime import datetime
import tempfile
import json

ROOT_DIR = Path(__file__).parent
load_dotenv(ROOT_DIR / '.env')

# MongoDB connection
mongo_url = os.environ['MONGO_URL']
client = AsyncIOMotorClient(mongo_url)
db = client[os.environ['DB_NAME']]

# Create the main app without a prefix
app = FastAPI()

# Create a router with the /api prefix
api_router = APIRouter(prefix="/api")

# Strategy Configuration Models
class StochasticSettings(BaseModel):
    k_period: int = 14
    d_period: int = 3
    slowing: int = 3
    method: str = "SMA"  # SMA, EMA, SMMA, LWMA
    price_field: str = "Low_High"  # Low_High, Close_Close

class StrategyConfig(BaseModel):
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    name: str
    initial_lot_size: float = 0.001
    profit_target: float = 2.0
    loss_threshold: float = 2.0
    timeframe: str = "M1"  # M1, M5, M15, M30, H1, H4, D1
    currency_pairs: List[str] = ["EURUSD", "GBPUSD", "USDJPY"]
    stochastic_settings: StochasticSettings = StochasticSettings()
    max_trades: int = 10
    magic_number: int = 123456
    created_at: datetime = Field(default_factory=datetime.utcnow)
    updated_at: datetime = Field(default_factory=datetime.utcnow)

class StrategyConfigCreate(BaseModel):
    name: str
    initial_lot_size: Optional[float] = 0.001
    profit_target: Optional[float] = 2.0
    loss_threshold: Optional[float] = 2.0
    timeframe: Optional[str] = "M1"
    currency_pairs: Optional[List[str]] = ["EURUSD", "GBPUSD", "USDJPY"]
    stochastic_settings: Optional[StochasticSettings] = StochasticSettings()
    max_trades: Optional[int] = 10
    magic_number: Optional[int] = 123456

class BacktestResult(BaseModel):
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    strategy_id: str
    total_trades: int
    winning_trades: int
    losing_trades: int
    total_profit: float
    max_drawdown: float
    win_rate: float
    profit_factor: float
    created_at: datetime = Field(default_factory=datetime.utcnow)

class MQL5Generator:
    @staticmethod
    def generate_ea_code(config: StrategyConfig) -> str:
        """Generate complete MQL5 Expert Advisor code based on strategy configuration."""
        
        stoch_settings = config.stochastic_settings
        
        mql5_code = f"""//+------------------------------------------------------------------+
//|                                        {config.name}.mq5 |
//|                        Copyright 2025, Emergent Trading System |
//|                                   MQL5 Expert Advisor - Fixed |
//+------------------------------------------------------------------+
#property copyright "Emergent Trading System"
#property link      "https://emergent.sh"
#property version   "1.00"
#property description "Stochastic-based Expert Advisor with lot doubling strategy"

//--- Include necessary libraries
#include <Trade\\Trade.mqh>

//--- Input parameters
input double   InitialLotSize = {config.initial_lot_size};      // Initial Lot Size
input double   ProfitTarget = {config.profit_target};           // Profit Target ($)
input double   LossThreshold = {config.loss_threshold};         // Loss Threshold ($)
input int      StochK = {stoch_settings.k_period};              // Stochastic %K Period
input int      StochD = {stoch_settings.d_period};              // Stochastic %D Period  
input int      StochSlowing = {stoch_settings.slowing};         // Stochastic Slowing
input int      MaxTrades = {config.max_trades};                 // Maximum Open Trades
input ulong    MagicNumber = {config.magic_number};             // Magic Number
input int      Slippage = 3;                                    // Slippage in points
input ENUM_TIMEFRAMES Timeframe = PERIOD_CURRENT;               // Timeframe for signals

//--- Global variables
CTrade         trade;                       // Trade object
int            stoch_handle;                // Stochastic indicator handle
double         stoch_main[];                // Stochastic main line buffer
double         stoch_signal[];              // Stochastic signal line buffer
double         current_lot_size;            // Current lot size
bool           trading_enabled = true;      // Trading enabled flag
double         initial_buy_price = 0;       // Initial buy price
double         initial_sell_price = 0;      // Initial sell price
bool           buy_sequence_active = false; // Buy sequence flag
bool           sell_sequence_active = false;// Sell sequence flag
datetime       last_candle_time = 0;        // Last candle time

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{{
    //--- Set magic number for trade object
    trade.SetExpertMagicNumber(MagicNumber);
    
    //--- Set slippage
    trade.SetDeviationInPoints(Slippage);
    
    //--- Initialize current lot size
    current_lot_size = InitialLotSize;
    
    //--- Create stochastic indicator handle
    stoch_handle = iStochastic(_Symbol, Timeframe, StochK, StochD, StochSlowing, MODE_SMA, STO_LOWHIGH);
    
    if(stoch_handle == INVALID_HANDLE)
    {{
        Print("Error creating Stochastic indicator handle: ", GetLastError());
        return(INIT_FAILED);
    }}
    
    //--- Set array as series
    ArraySetAsSeries(stoch_main, true);
    ArraySetAsSeries(stoch_signal, true);
    
    //--- Print initialization info
    Print("Expert Advisor initialized successfully");
    Print("Symbol: ", _Symbol);
    Print("Initial Lot Size: ", InitialLotSize);
    Print("Profit Target: $", ProfitTarget);
    Print("Loss Threshold: $", LossThreshold);
    Print("Magic Number: ", MagicNumber);
    
    return(INIT_SUCCEEDED);
}}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{{
    //--- Release indicator handle
    if(stoch_handle != INVALID_HANDLE)
        IndicatorRelease(stoch_handle);
    
    Print("Expert Advisor deinitialized. Reason: ", reason);
}}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{{
    if(!trading_enabled) 
        return;
    
    //--- Check for new candle
    datetime current_candle_time = iTime(_Symbol, Timeframe, 0);
    if(current_candle_time == last_candle_time) 
        return;
    last_candle_time = current_candle_time;
    
    //--- Calculate total profit
    double total_profit = CalculateTotalProfit();
    
    //--- Close all trades if profit target reached
    if(total_profit >= ProfitTarget)
    {{
        CloseAllTrades();
        ResetStrategy();
        Print("Profit target reached: $", total_profit);
        return;
    }}
    
    //--- Get stochastic values
    if(!GetStochasticValues())
        return;
    
    //--- Count current trades
    int total_trades = CountTrades();
    if(total_trades >= MaxTrades) 
    {{
        Print("Maximum trades reached: ", total_trades);
        return;
    }}
    
    //--- Execute trading logic
    ExecuteTradingLogic();
}}

//+------------------------------------------------------------------+
//| Get Stochastic indicator values                                  |
//+------------------------------------------------------------------+
bool GetStochasticValues()
{{
    //--- Get stochastic values
    if(CopyBuffer(stoch_handle, 0, 0, 2, stoch_main) < 2)
    {{
        Print("Error getting Stochastic main line values: ", GetLastError());
        return false;
    }}
    
    if(CopyBuffer(stoch_handle, 1, 0, 2, stoch_signal) < 2)
    {{
        Print("Error getting Stochastic signal line values: ", GetLastError());
        return false;
    }}
    
    return true;
}}

//+------------------------------------------------------------------+
//| Execute main trading logic                                       |
//+------------------------------------------------------------------+
void ExecuteTradingLogic()
{{
    double current_main = stoch_main[0];
    double current_signal = stoch_signal[0];
    
    //--- Initial entry logic (when no sequence is active)
    if(!buy_sequence_active && !sell_sequence_active)
    {{
        if(current_main > current_signal)
        {{
            OpenBuyTrade();
        }}
        else if(current_main < current_signal)
        {{
            OpenSellTrade();
        }}
    }}
    else
    {{
        //--- Handle existing trading sequences
        HandleTradeSequence();
    }}
}}

//+------------------------------------------------------------------+
//| Open Buy Trade                                                   |
//+------------------------------------------------------------------+
bool OpenBuyTrade()
{{
    double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    
    if(trade.Buy(current_lot_size, _Symbol, ask, 0, 0, "Stoch EA Buy"))
    {{
        if(!buy_sequence_active)
        {{
            initial_buy_price = ask;
            buy_sequence_active = true;
            current_lot_size = InitialLotSize;
        }}
        
        Print("Buy trade opened: Lot=", current_lot_size, " Price=", ask, " Ticket=", trade.ResultOrder());
        return true;
    }}
    else
    {{
        Print("Error opening buy trade: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
        return false;
    }}
}}

//+------------------------------------------------------------------+
//| Open Sell Trade                                                  |
//+------------------------------------------------------------------+
bool OpenSellTrade()
{{
    double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    
    if(trade.Sell(current_lot_size, _Symbol, bid, 0, 0, "Stoch EA Sell"))
    {{
        if(!sell_sequence_active)
        {{
            initial_sell_price = bid;
            sell_sequence_active = true;
            current_lot_size = InitialLotSize;
        }}
        
        Print("Sell trade opened: Lot=", current_lot_size, " Price=", bid, " Ticket=", trade.ResultOrder());
        return true;
    }}
    else
    {{
        Print("Error opening sell trade: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
        return false;
    }}
}}

//+------------------------------------------------------------------+
//| Handle trade sequence logic                                      |
//+------------------------------------------------------------------+
void HandleTradeSequence()
{{
    double current_price_buy = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    double current_price_sell = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    
    //--- Handle buy sequence
    if(buy_sequence_active)
    {{
        double loss_amount = (initial_buy_price - current_price_sell) * current_lot_size * 100000;
        
        if(loss_amount >= LossThreshold)
        {{
            current_lot_size *= 2.0;  // Double lot size
            OpenSellTrade();          // Open counter trade
        }}
        else if(current_price_buy > initial_buy_price)
        {{
            current_lot_size *= 2.0;
            OpenBuyTrade();           // Continue in same direction
        }}
    }}
    
    //--- Handle sell sequence
    if(sell_sequence_active)
    {{
        double loss_amount = (current_price_buy - initial_sell_price) * current_lot_size * 100000;
        
        if(loss_amount >= LossThreshold)
        {{
            current_lot_size *= 2.0;  // Double lot size
            OpenBuyTrade();           // Open counter trade
        }}
        else if(current_price_sell < initial_sell_price)
        {{
            current_lot_size *= 2.0;
            OpenSellTrade();          // Continue in same direction
        }}
    }}
}}

//+------------------------------------------------------------------+
//| Calculate total profit of all trades                            |
//+------------------------------------------------------------------+
double CalculateTotalProfit()
{{
    double total_profit = 0.0;
    
    //--- Check all open positions
    for(int i = 0; i < PositionsTotal(); i++)
    {{
        if(PositionGetTicket(i) > 0)
        {{
            if(PositionGetInteger(POSITION_MAGIC) == MagicNumber && 
               PositionGetString(POSITION_SYMBOL) == _Symbol)
            {{
                total_profit += PositionGetDouble(POSITION_PROFIT) + 
                               PositionGetDouble(POSITION_SWAP);
            }}
        }}
    }}
    
    return total_profit;
}}

//+------------------------------------------------------------------+
//| Count total number of trades                                     |
//+------------------------------------------------------------------+
int CountTrades()
{{
    int count = 0;
    
    //--- Count all open positions
    for(int i = 0; i < PositionsTotal(); i++)
    {{
        if(PositionGetTicket(i) > 0)
        {{
            if(PositionGetInteger(POSITION_MAGIC) == MagicNumber && 
               PositionGetString(POSITION_SYMBOL) == _Symbol)
            {{
                count++;
            }}
        }}
    }}
    
    return count;
}}

//+------------------------------------------------------------------+
//| Close all trades                                                 |
//+------------------------------------------------------------------+
void CloseAllTrades()
{{
    //--- Close all positions for this symbol and magic number
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {{
        if(PositionGetTicket(i) > 0)
        {{
            if(PositionGetInteger(POSITION_MAGIC) == MagicNumber && 
               PositionGetString(POSITION_SYMBOL) == _Symbol)
            {{
                ulong ticket = PositionGetInteger(POSITION_TICKET);
                if(!trade.PositionClose(ticket))
                {{
                    Print("Error closing position ", ticket, ": ", trade.ResultRetcode());
                }}
                else
                {{
                    Print("Position closed: ", ticket);
                }}
            }}
        }}
    }}
    
    double final_profit = CalculateTotalProfit();
    Print("All trades closed. Final profit: $", final_profit);
}}

//+------------------------------------------------------------------+
//| Reset strategy variables                                         |
//+------------------------------------------------------------------+
void ResetStrategy()
{{
    current_lot_size = InitialLotSize;
    initial_buy_price = 0;
    initial_sell_price = 0;
    buy_sequence_active = false;
    sell_sequence_active = false;
    
    Print("Strategy reset. Ready for new entry signals.");
}}

//+------------------------------------------------------------------+
//| Trade event handler                                              |
//+------------------------------------------------------------------+
void OnTrade()
{{
    //--- Handle trade events if needed
    Print("Trade event occurred");
}}

//+------------------------------------------------------------------+
//| Timer event handler                                              |
//+------------------------------------------------------------------+
void OnTimer()
{{
    //--- Handle timer events if needed
}}
"""
        return mql5_code

# API Routes
@api_router.get("/")
async def root():
    return {"message": "MQ5 Expert Advisor Generator API", "version": "1.0"}

@api_router.post("/strategies", response_model=StrategyConfig)
async def create_strategy(strategy: StrategyConfigCreate):
    """Create a new trading strategy configuration."""
    strategy_dict = strategy.dict()
    strategy_obj = StrategyConfig(**strategy_dict)
    
    await db.strategies.insert_one(strategy_obj.dict())
    return strategy_obj

@api_router.get("/strategies", response_model=List[StrategyConfig])
async def get_strategies():
    """Get all trading strategy configurations."""
    strategies = await db.strategies.find().to_list(100)
    return [StrategyConfig(**strategy) for strategy in strategies]

@api_router.get("/strategies/{strategy_id}", response_model=StrategyConfig)
async def get_strategy(strategy_id: str):
    """Get a specific trading strategy configuration."""
    strategy = await db.strategies.find_one({"id": strategy_id})
    if not strategy:
        raise HTTPException(status_code=404, detail="Strategy not found")
    return StrategyConfig(**strategy)

@api_router.put("/strategies/{strategy_id}", response_model=StrategyConfig)
async def update_strategy(strategy_id: str, strategy_update: StrategyConfigCreate):
    """Update a trading strategy configuration."""
    existing_strategy = await db.strategies.find_one({"id": strategy_id})
    if not existing_strategy:
        raise HTTPException(status_code=404, detail="Strategy not found")
    
    update_data = strategy_update.dict(exclude_unset=True)
    update_data["updated_at"] = datetime.utcnow()
    
    await db.strategies.update_one({"id": strategy_id}, {"$set": update_data})
    
    updated_strategy = await db.strategies.find_one({"id": strategy_id})
    return StrategyConfig(**updated_strategy)

@api_router.delete("/strategies/{strategy_id}")
async def delete_strategy(strategy_id: str):
    """Delete a trading strategy configuration."""
    result = await db.strategies.delete_one({"id": strategy_id})
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Strategy not found")
    return {"message": "Strategy deleted successfully"}

@api_router.get("/strategies/{strategy_id}/generate-ea")
async def generate_ea_code(strategy_id: str):
    """Generate MQL5 Expert Advisor code for a strategy."""
    strategy = await db.strategies.find_one({"id": strategy_id})
    if not strategy:
        raise HTTPException(status_code=404, detail="Strategy not found")
    
    strategy_obj = StrategyConfig(**strategy)
    mql5_code = MQL5Generator.generate_ea_code(strategy_obj)
    
    return {"mql5_code": mql5_code, "strategy_name": strategy_obj.name}

@api_router.get("/strategies/{strategy_id}/download-ea")
async def download_ea_file(strategy_id: str):
    """Download MQL5 Expert Advisor file for a strategy."""
    strategy = await db.strategies.find_one({"id": strategy_id})
    if not strategy:
        raise HTTPException(status_code=404, detail="Strategy not found")
    
    strategy_obj = StrategyConfig(**strategy)
    mql5_code = MQL5Generator.generate_ea_code(strategy_obj)
    
    # Create temporary file
    with tempfile.NamedTemporaryFile(mode='w', suffix='.mq5', delete=False) as temp_file:
        temp_file.write(mql5_code)
        temp_file_path = temp_file.name
    
    filename = f"{strategy_obj.name.replace(' ', '_')}_EA.mq5"
    
    return FileResponse(
        path=temp_file_path,
        filename=filename,
        media_type='application/octet-stream'
    )

@api_router.post("/strategies/{strategy_id}/backtest")
async def run_backtest(strategy_id: str, backtest_params: Dict[str, Any] = None):
    """Run backtesting simulation for a strategy."""
    strategy = await db.strategies.find_one({"id": strategy_id})
    if not strategy:
        raise HTTPException(status_code=404, detail="Strategy not found")
    
    # Placeholder for backtesting logic
    # In a real implementation, this would run historical data simulation
    result = BacktestResult(
        strategy_id=strategy_id,
        total_trades=150,
        winning_trades=95,
        losing_trades=55,
        total_profit=1250.50,
        max_drawdown=350.25,
        win_rate=63.33,
        profit_factor=1.85
    )
    
    await db.backtest_results.insert_one(result.dict())
    return result

@api_router.get("/strategies/{strategy_id}/backtest-results", response_model=List[BacktestResult])
async def get_backtest_results(strategy_id: str):
    """Get backtesting results for a strategy."""
    results = await db.backtest_results.find({"strategy_id": strategy_id}).to_list(100)
    return [BacktestResult(**result) for result in results]

# Include the router in the main app
app.include_router(api_router)

app.add_middleware(
    CORSMiddleware,
    allow_credentials=True,
    allow_origins=os.environ.get('CORS_ORIGINS', '*').split(','),
    allow_methods=["*"],
    allow_headers=["*"],
)

# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)

@app.on_event("shutdown")
async def shutdown_db_client():
    client.close()