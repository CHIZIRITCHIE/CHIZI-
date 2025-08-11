import requests
import sys
import json
from datetime import datetime

class MQ5APITester:
    def __init__(self, base_url="https://bfdb9985-2770-42b6-a741-9ba89b18369a.preview.emergentagent.com"):
        self.base_url = base_url
        self.api_url = f"{base_url}/api"
        self.tests_run = 0
        self.tests_passed = 0
        self.created_strategy_id = None

    def run_test(self, name, method, endpoint, expected_status, data=None, response_type='json'):
        """Run a single API test"""
        url = f"{self.api_url}/{endpoint}" if endpoint else f"{self.api_url}"
        headers = {'Content-Type': 'application/json'}

        self.tests_run += 1
        print(f"\n🔍 Testing {name}...")
        print(f"   URL: {url}")
        
        try:
            if method == 'GET':
                response = requests.get(url, headers=headers)
            elif method == 'POST':
                response = requests.post(url, json=data, headers=headers)
            elif method == 'PUT':
                response = requests.put(url, json=data, headers=headers)
            elif method == 'DELETE':
                response = requests.delete(url, headers=headers)

            success = response.status_code == expected_status
            if success:
                self.tests_passed += 1
                print(f"✅ Passed - Status: {response.status_code}")
                if response_type == 'json' and response.content:
                    try:
                        return success, response.json()
                    except:
                        return success, response.text
                else:
                    return success, response.content
            else:
                print(f"❌ Failed - Expected {expected_status}, got {response.status_code}")
                print(f"   Response: {response.text[:200]}...")
                return False, {}

        except Exception as e:
            print(f"❌ Failed - Error: {str(e)}")
            return False, {}

    def test_root_endpoint(self):
        """Test the root API endpoint"""
        success, response = self.run_test(
            "Root API Endpoint",
            "GET",
            "",
            200
        )
        if success:
            print(f"   Response: {response}")
        return success

    def test_create_strategy(self):
        """Test creating a new strategy with the specified test data from review request"""
        test_strategy = {
            "name": "Fixed Stochastic Strategy",
            "initial_lot_size": 0.01,
            "profit_target": 5.0,
            "loss_threshold": 3.0,
            "timeframe": "M15",
            "currency_pairs": ["EURUSD", "GBPUSD", "USDJPY"],
            "stochastic_settings": {
                "k_period": 21,
                "d_period": 5,
                "slowing": 5,
                "method": "SMA",
                "price_field": "Low_High"
            },
            "max_trades": 10,
            "magic_number": 123456
        }

        success, response = self.run_test(
            "Create Strategy",
            "POST",
            "strategies",
            200,
            data=test_strategy
        )
        
        if success and 'id' in response:
            self.created_strategy_id = response['id']
            print(f"   Created strategy ID: {self.created_strategy_id}")
            print(f"   Strategy name: {response.get('name')}")
            return True
        return False

    def test_get_strategies(self):
        """Test getting all strategies"""
        success, response = self.run_test(
            "Get All Strategies",
            "GET",
            "strategies",
            200
        )
        
        if success:
            print(f"   Found {len(response)} strategies")
            if response and len(response) > 0:
                print(f"   First strategy: {response[0].get('name', 'Unknown')}")
        return success

    def test_get_single_strategy(self):
        """Test getting a single strategy by ID"""
        if not self.created_strategy_id:
            print("❌ No strategy ID available for single strategy test")
            return False

        success, response = self.run_test(
            "Get Single Strategy",
            "GET",
            f"strategies/{self.created_strategy_id}",
            200
        )
        
        if success:
            print(f"   Strategy name: {response.get('name')}")
            print(f"   Timeframe: {response.get('timeframe')}")
            print(f"   Currency pairs: {response.get('currency_pairs')}")
        return success

    def test_update_strategy(self):
        """Test updating a strategy"""
        if not self.created_strategy_id:
            print("❌ No strategy ID available for update test")
            return False

        update_data = {
            "name": "Updated Test Stochastic EA",
            "profit_target": 3.0,
            "loss_threshold": 1.5
        }

        success, response = self.run_test(
            "Update Strategy",
            "PUT",
            f"strategies/{self.created_strategy_id}",
            200,
            data=update_data
        )
        
        if success:
            print(f"   Updated strategy name: {response.get('name')}")
            print(f"   Updated profit target: {response.get('profit_target')}")
        return success

    def test_generate_ea_code(self):
        """Test generating MQL5 EA code and analyze for proper MQL5 syntax"""
        if not self.created_strategy_id:
            print("❌ No strategy ID available for EA generation test")
            return False

        success, response = self.run_test(
            "Generate EA Code",
            "GET",
            f"strategies/{self.created_strategy_id}/generate-ea",
            200
        )
        
        if success:
            mql5_code = response.get('mql5_code', '')
            strategy_name = response.get('strategy_name', '')
            print(f"   Strategy name: {strategy_name}")
            print(f"   Generated MQL5 code length: {len(mql5_code)} characters")
            
            # Analyze MQL5 code for proper syntax and features
            self.analyze_mql5_code_quality(mql5_code)
                
        return success

    def analyze_mql5_code_quality(self, mql5_code):
        """Comprehensive analysis of MQL5 code quality and syntax"""
        print("\n📋 MQL5 Code Quality Analysis:")
        print("-" * 40)
        
        # Check for proper MQL5 includes (not MQL4)
        if '#include <Trade\\Trade.mqh>' in mql5_code:
            print("   ✅ Proper MQL5 Trade library include found")
        else:
            print("   ❌ Missing proper MQL5 Trade library include")
            
        # Check for CTrade class usage
        if 'CTrade' in mql5_code and 'trade;' in mql5_code:
            print("   ✅ CTrade class object declaration found")
        else:
            print("   ❌ Missing CTrade class object declaration")
            
        # Check for modern MQL5 trading functions (not old MQL4)
        if 'trade.Buy(' in mql5_code and 'trade.Sell(' in mql5_code:
            print("   ✅ Modern MQL5 trading functions (trade.Buy/Sell) found")
        else:
            print("   ❌ Missing modern MQL5 trading functions")
            
        # Check for proper position management (MQL5 style)
        if 'PositionsTotal()' in mql5_code and 'PositionGetTicket(' in mql5_code:
            print("   ✅ Modern MQL5 position management functions found")
        else:
            print("   ❌ Missing modern MQL5 position management functions")
            
        # Check for indicator handle usage with CopyBuffer
        if 'iStochastic(' in mql5_code and 'CopyBuffer(' in mql5_code:
            print("   ✅ Proper indicator handle creation and CopyBuffer usage found")
        else:
            print("   ❌ Missing proper indicator handle or CopyBuffer usage")
            
        # Check for ulong type usage (MQL5 feature)
        if 'ulong' in mql5_code:
            print("   ✅ Modern ulong type usage found")
        else:
            print("   ❌ Missing modern ulong type usage")
            
        # Check for proper array handling
        if 'ArraySetAsSeries(' in mql5_code:
            print("   ✅ Proper array handling with ArraySetAsSeries found")
        else:
            print("   ❌ Missing proper array handling")
            
        # Check for old MQL4 functions that shouldn't be there
        old_mql4_functions = ['OrderSend(', 'OrdersTotal(', 'OrderSelect(', 'OrderClose(']
        old_found = [func for func in old_mql4_functions if func in mql5_code]
        if old_found:
            print(f"   ❌ Found old MQL4 functions: {', '.join(old_found)}")
        else:
            print("   ✅ No old MQL4 functions found - code is MQL5 compliant")
            
        # Check for strategy-specific parameters from test request
        if 'InitialLotSize = 0.01' in mql5_code:
            print("   ✅ Correct initial lot size (0.01) parameter found")
        else:
            print("   ❌ Initial lot size parameter not found or incorrect")
            
        if 'ProfitTarget = 5' in mql5_code:
            print("   ✅ Correct profit target ($5.0) parameter found")
        else:
            print("   ❌ Profit target parameter not found or incorrect")
            
        if 'LossThreshold = 3' in mql5_code:
            print("   ✅ Correct loss threshold ($3.0) parameter found")
        else:
            print("   ❌ Loss threshold parameter not found or incorrect")
            
        if 'StochK = 21' in mql5_code:
            print("   ✅ Correct Stochastic K=21 parameter found")
        else:
            print("   ❌ Stochastic K parameter not found or incorrect")
            
        if 'StochD = 5' in mql5_code:
            print("   ✅ Correct Stochastic D=5 parameter found")
        else:
            print("   ❌ Stochastic D parameter not found or incorrect")
            
        if 'StochSlowing = 5' in mql5_code:
            print("   ✅ Correct Stochastic Slowing=5 parameter found")
        else:
            print("   ❌ Stochastic Slowing parameter not found or incorrect")
            
        # Check for proper error handling
        if 'GetLastError()' in mql5_code:
            print("   ✅ Error handling with GetLastError() found")
        else:
            print("   ❌ Missing proper error handling")
            
        # Check for proper memory management
        if 'IndicatorRelease(' in mql5_code:
            print("   ✅ Proper memory management for indicator handles found")
        else:
            print("   ❌ Missing proper memory management")
            
        # Overall assessment
        print("\n📊 Overall MQL5 Code Assessment:")
        modern_features = [
            '#include <Trade\\Trade.mqh>' in mql5_code,
            'CTrade' in mql5_code,
            'trade.Buy(' in mql5_code,
            'PositionsTotal()' in mql5_code,
            'CopyBuffer(' in mql5_code,
            'ulong' in mql5_code,
            'ArraySetAsSeries(' in mql5_code
        ]
        
        old_features = any(func in mql5_code for func in ['OrderSend(', 'OrdersTotal(', 'OrderSelect('])
        
        modern_count = sum(modern_features)
        total_modern = len(modern_features)
        
        if modern_count >= total_modern * 0.9 and not old_features:
            print("   🎉 EXCELLENT: Code is fully MQL5 compliant with modern syntax")
        elif modern_count >= total_modern * 0.7 and not old_features:
            print("   ✅ GOOD: Code is mostly MQL5 compliant")
        elif old_features:
            print("   ❌ POOR: Code contains old MQL4 syntax - needs fixing")
        else:
            print("   ⚠️  FAIR: Code needs improvement for full MQL5 compliance")

    def test_download_ea_file(self):
        """Test downloading EA file"""
        if not self.created_strategy_id:
            print("❌ No strategy ID available for EA download test")
            return False

        url = f"{self.api_url}/strategies/{self.created_strategy_id}/download-ea"
        print(f"\n🔍 Testing Download EA File...")
        print(f"   URL: {url}")
        
        try:
            response = requests.get(url)
            success = response.status_code == 200
            
            if success:
                self.tests_passed += 1
                print(f"✅ Passed - Status: {response.status_code}")
                print(f"   Content-Type: {response.headers.get('content-type', 'Unknown')}")
                print(f"   Content-Length: {len(response.content)} bytes")
                
                # Check if it's a valid MQL5 file
                content = response.content.decode('utf-8', errors='ignore')
                if '#property copyright' in content and 'OnInit()' in content:
                    print("   ✅ Downloaded file appears to be valid MQL5 code")
                else:
                    print("   ⚠️  Downloaded file may not be valid MQL5 code")
            else:
                print(f"❌ Failed - Expected 200, got {response.status_code}")
                
            self.tests_run += 1
            return success
            
        except Exception as e:
            print(f"❌ Failed - Error: {str(e)}")
            self.tests_run += 1
            return False

    def test_run_backtest(self):
        """Test running backtest"""
        if not self.created_strategy_id:
            print("❌ No strategy ID available for backtest test")
            return False

        success, response = self.run_test(
            "Run Backtest",
            "POST",
            f"strategies/{self.created_strategy_id}/backtest",
            200
        )
        
        if success:
            print(f"   Total trades: {response.get('total_trades')}")
            print(f"   Winning trades: {response.get('winning_trades')}")
            print(f"   Win rate: {response.get('win_rate')}%")
            print(f"   Total profit: ${response.get('total_profit')}")
            print(f"   Profit factor: {response.get('profit_factor')}")
        return success

    def test_get_backtest_results(self):
        """Test getting backtest results"""
        if not self.created_strategy_id:
            print("❌ No strategy ID available for backtest results test")
            return False

        success, response = self.run_test(
            "Get Backtest Results",
            "GET",
            f"strategies/{self.created_strategy_id}/backtest-results",
            200
        )
        
        if success:
            print(f"   Found {len(response)} backtest results")
        return success

    def test_delete_strategy(self):
        """Test deleting a strategy (run this last)"""
        if not self.created_strategy_id:
            print("❌ No strategy ID available for delete test")
            return False

        success, response = self.run_test(
            "Delete Strategy",
            "DELETE",
            f"strategies/{self.created_strategy_id}",
            200
        )
        
        if success:
            print(f"   Strategy deleted successfully")
        return success

def main():
    print("🚀 Starting MQ5 Expert Advisor Generator API Tests")
    print("=" * 60)
    
    tester = MQ5APITester()
    
    # Run all tests in sequence
    test_results = []
    
    # Basic API tests
    test_results.append(("Root Endpoint", tester.test_root_endpoint()))
    test_results.append(("Create Strategy", tester.test_create_strategy()))
    test_results.append(("Get All Strategies", tester.test_get_strategies()))
    test_results.append(("Get Single Strategy", tester.test_get_single_strategy()))
    test_results.append(("Update Strategy", tester.test_update_strategy()))
    
    # MQL5 Generation tests
    test_results.append(("Generate EA Code", tester.test_generate_ea_code()))
    test_results.append(("Download EA File", tester.test_download_ea_file()))
    
    # Backtesting tests
    test_results.append(("Run Backtest", tester.test_run_backtest()))
    test_results.append(("Get Backtest Results", tester.test_get_backtest_results()))
    
    # Cleanup
    test_results.append(("Delete Strategy", tester.test_delete_strategy()))
    
    # Print summary
    print("\n" + "=" * 60)
    print("📊 TEST SUMMARY")
    print("=" * 60)
    
    for test_name, result in test_results:
        status = "✅ PASS" if result else "❌ FAIL"
        print(f"{status} {test_name}")
    
    print(f"\nTotal Tests: {tester.tests_run}")
    print(f"Passed: {tester.tests_passed}")
    print(f"Failed: {tester.tests_run - tester.tests_passed}")
    print(f"Success Rate: {(tester.tests_passed/tester.tests_run)*100:.1f}%")
    
    if tester.tests_passed == tester.tests_run:
        print("\n🎉 All tests passed! Backend API is working correctly.")
        return 0
    else:
        print(f"\n⚠️  {tester.tests_run - tester.tests_passed} test(s) failed. Check the issues above.")
        return 1

if __name__ == "__main__":
    sys.exit(main())