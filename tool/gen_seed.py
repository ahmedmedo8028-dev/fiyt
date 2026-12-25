#!/usr/bin/env python3
"""Generates the starter catalog (foods, muscles, splits, exercises).

Outputs (run from the project root):
  lib/core/seed/seed_data.dart   used by the app to seed the local database
  ../fitness_seed.sql            same rows for Supabase (same ids, so they never duplicate)

Ids are UUIDv5 of the item name, so the app and the server always agree.
Re-run after editing the lists:  python3 tool/gen_seed.py
"""
import uuid, pathlib

NS = uuid.UUID('6f1b8c5e-2a47-4d0e-9b53-0c1a7e5d4f10')
def uid(kind, key): return str(uuid.uuid5(NS, f'{kind}:{key}'))
def q(s): return "'" + s.replace("'", "''") + "'"
def d(s): return "'" + s.replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$") + "'"

# ---------------------------------------------------------------- foods
# name, serving_g, kcal, protein, carbs, fat  (values per serving; mostly per 100 g, cooked unless noted)
FOODS = [
 # eggs & dairy
 ("Egg (whole, 1 large)", 50, 72, 6.3, 0.4, 4.8),
 ("Egg white (1 large)", 33, 17, 3.6, 0.2, 0.1),
 ("Boiled egg (1 large)", 50, 78, 6.3, 0.6, 5.3),
 ("Milk (whole)", 100, 61, 3.2, 4.8, 3.3),
 ("Milk (skimmed)", 100, 34, 3.4, 5.0, 0.1),
 ("Yogurt (plain, whole)", 100, 61, 3.5, 4.7, 3.3),
 ("Greek yogurt (0% fat)", 100, 59, 10.2, 3.6, 0.4),
 ("Cottage cheese", 100, 98, 11.1, 3.4, 4.3),
 ("Feta cheese", 100, 264, 14.2, 4.1, 21.3),
 ("Cheddar cheese", 100, 403, 24.9, 1.3, 33.1),
 ("Mozzarella cheese", 100, 280, 28.0, 3.1, 17.1),
 ("Butter", 100, 717, 0.9, 0.1, 81.1),
 ("Labneh", 100, 160, 6.0, 4.0, 13.0),
 # meat & fish
 ("Chicken breast (cooked)", 100, 165, 31.0, 0.0, 3.6),
 ("Chicken thigh (cooked, skinless)", 100, 209, 26.0, 0.0, 10.9),
 ("Beef (lean, cooked)", 100, 250, 26.0, 0.0, 15.0),
 ("Ground beef 90% lean (cooked)", 100, 217, 26.1, 0.0, 11.8),
 ("Lamb (cooked)", 100, 294, 25.6, 0.0, 20.9),
 ("Liver (beef, cooked)", 100, 175, 27.0, 5.1, 4.7),
 ("Turkey breast (cooked)", 100, 135, 30.1, 0.0, 0.7),
 ("Tuna (canned in water)", 100, 116, 25.5, 0.0, 0.8),
 ("Salmon (cooked)", 100, 206, 22.1, 0.0, 12.4),
 ("Tilapia (cooked)", 100, 128, 26.2, 0.0, 2.7),
 ("Shrimp (cooked)", 100, 99, 24.0, 0.2, 0.3),
 ("Sardines (canned in oil)", 100, 208, 24.6, 0.0, 11.5),
 # rice, grains, bread, pasta
 ("White rice (cooked)", 100, 130, 2.7, 28.2, 0.3),
 ("Brown rice (cooked)", 100, 123, 2.7, 25.6, 1.0),
 ("Basmati rice (cooked)", 100, 121, 3.5, 25.2, 0.4),
 ("Rice (uncooked)", 100, 365, 7.1, 80.0, 0.7),
 ("Pasta (cooked)", 100, 158, 5.8, 30.9, 0.9),
 ("Whole wheat pasta (cooked)", 100, 124, 5.3, 26.5, 0.5),
 ("Vermicelli (cooked)", 100, 140, 4.5, 28.0, 0.8),
 ("Couscous (cooked)", 100, 112, 3.8, 23.2, 0.2),
 ("Oats (dry)", 100, 389, 16.9, 66.3, 6.9),
 ("Oatmeal (cooked in water)", 100, 71, 2.5, 12.0, 1.5),
 ("Bulgur (cooked)", 100, 83, 3.1, 18.6, 0.2),
 ("Freekeh (cooked)", 100, 120, 4.5, 24.0, 0.9),
 ("Quinoa (cooked)", 100, 120, 4.4, 21.3, 1.9),
 ("Baladi bread", 100, 275, 9.0, 55.0, 1.2),
 ("White bread", 100, 265, 9.0, 49.0, 3.2),
 ("Whole wheat bread", 100, 247, 13.0, 41.0, 3.4),
 ("Toast (1 slice)", 28, 74, 2.6, 13.8, 0.9),
 ("Pita bread", 100, 275, 9.1, 55.7, 1.2),
 ("Corn flakes", 100, 357, 7.5, 84.0, 0.4),
 # potatoes & starches
 ("Potato (boiled)", 100, 87, 1.9, 20.1, 0.1),
 ("Potato (baked)", 100, 93, 2.5, 21.2, 0.1),
 ("Sweet potato (baked)", 100, 90, 2.0, 20.7, 0.2),
 ("French fries", 100, 312, 3.4, 41.4, 14.7),
 # legumes
 ("Lentils (cooked)", 100, 116, 9.0, 20.1, 0.4),
 ("Chickpeas (cooked)", 100, 164, 8.9, 27.4, 2.6),
 ("Fava beans / Foul (cooked)", 100, 110, 7.6, 19.7, 0.4),
 ("Kidney beans (cooked)", 100, 127, 8.7, 22.8, 0.5),
 ("White beans (cooked)", 100, 139, 9.7, 25.1, 0.4),
 ("Hummus", 100, 166, 7.9, 14.3, 9.6),
 ("Tahini", 100, 595, 17.0, 21.2, 53.8),
 ("Falafel (1 piece)", 17, 57, 2.3, 5.4, 3.0),
 # vegetables
 ("Tomato", 100, 18, 0.9, 3.9, 0.2),
 ("Cucumber", 100, 15, 0.7, 3.6, 0.1),
 ("Lettuce", 100, 15, 1.4, 2.9, 0.2),
 ("Carrot", 100, 41, 0.9, 9.6, 0.2),
 ("Onion", 100, 40, 1.1, 9.3, 0.1),
 ("Garlic", 100, 149, 6.4, 33.1, 0.5),
 ("Bell pepper", 100, 31, 1.0, 6.0, 0.3),
 ("Broccoli (cooked)", 100, 35, 2.4, 7.2, 0.4),
 ("Cauliflower (cooked)", 100, 23, 1.8, 4.1, 0.5),
 ("Spinach (cooked)", 100, 23, 3.0, 3.8, 0.3),
 ("Zucchini (cooked)", 100, 17, 1.2, 3.1, 0.3),
 ("Eggplant (cooked)", 100, 35, 0.8, 8.7, 0.2),
 ("Green beans (cooked)", 100, 35, 1.9, 7.9, 0.3),
 ("Peas (cooked)", 100, 84, 5.4, 15.6, 0.2),
 ("Okra (cooked)", 100, 22, 1.9, 4.5, 0.2),
 ("Cabbage", 100, 25, 1.3, 5.8, 0.1),
 ("Molokhia (cooked)", 100, 40, 4.0, 5.0, 0.8),
 ("Mushrooms", 100, 22, 3.1, 3.3, 0.3),
 ("Corn (cooked)", 100, 96, 3.4, 21.0, 1.5),
 ("Pumpkin (cooked)", 100, 20, 0.7, 4.9, 0.1),
 # fruit
 ("Banana", 100, 89, 1.1, 22.8, 0.3),
 ("Apple", 100, 52, 0.3, 13.8, 0.2),
 ("Orange", 100, 47, 0.9, 11.8, 0.1),
 ("Mandarin", 100, 53, 0.8, 13.3, 0.3),
 ("Grapes", 100, 69, 0.7, 18.1, 0.2),
 ("Strawberries", 100, 32, 0.7, 7.7, 0.3),
 ("Watermelon", 100, 30, 0.6, 7.6, 0.2),
 ("Mango", 100, 60, 0.8, 15.0, 0.4),
 ("Pomegranate", 100, 83, 1.7, 18.7, 1.2),
 ("Dates", 100, 282, 2.5, 75.0, 0.4),
 ("Figs (fresh)", 100, 74, 0.8, 19.2, 0.3),
 ("Guava", 100, 68, 2.6, 14.3, 1.0),
 ("Peach", 100, 39, 0.9, 9.5, 0.3),
 ("Pear", 100, 57, 0.4, 15.2, 0.1),
 ("Pineapple", 100, 50, 0.5, 13.1, 0.1),
 ("Avocado", 100, 160, 2.0, 8.5, 14.7),
 ("Raisins", 100, 299, 3.1, 79.2, 0.5),
 # nuts, seeds, fats
 ("Almonds", 100, 579, 21.2, 21.6, 49.9),
 ("Walnuts", 100, 654, 15.2, 13.7, 65.2),
 ("Peanuts", 100, 567, 25.8, 16.1, 49.2),
 ("Peanut butter", 100, 588, 25.1, 20.0, 50.4),
 ("Cashews", 100, 553, 18.2, 30.2, 43.9),
 ("Pistachios", 100, 560, 20.2, 27.2, 45.3),
 ("Chia seeds", 100, 486, 16.5, 42.1, 30.7),
 ("Olive oil (1 tbsp)", 14, 119, 0.0, 0.0, 13.5),
 ("Vegetable oil (1 tbsp)", 14, 124, 0.0, 0.0, 14.0),
 ("Ghee (1 tbsp)", 14, 126, 0.0, 0.0, 14.0),
 ("Olives", 100, 115, 0.8, 6.3, 10.7),
 # sweets, drinks, supplements
 ("Honey (1 tbsp)", 21, 64, 0.1, 17.3, 0.0),
 ("Sugar (1 tsp)", 4, 16, 0.0, 4.0, 0.0),
 ("Dark chocolate 70%", 100, 598, 7.8, 45.9, 42.6),
 ("Orange juice", 100, 45, 0.7, 10.4, 0.2),
 ("Whey protein (1 scoop)", 30, 120, 24.0, 3.0, 1.5),
 ("Tea (no sugar)", 100, 1, 0.0, 0.3, 0.0),
 ("Black coffee", 100, 1, 0.1, 0.0, 0.0),
 # prepared
 ("Koshari", 100, 150, 4.5, 26.0, 3.0),
 ("Ta'ameya sandwich", 150, 350, 12.0, 45.0, 14.0),
 ("Shawarma chicken sandwich", 200, 430, 28.0, 40.0, 17.0),
]


# Arabic names: first is shown in the app, the rest are extra words that also find the food.
ARABIC = {
 'Egg (whole, 1 large)': 'بيضة|بيض', 'Egg white (1 large)': 'بياض بيض', 'Boiled egg (1 large)': 'بيضة مسلوقة|بيض مسلوق',
 'Milk (whole)': 'لبن كامل الدسم|حليب', 'Milk (skimmed)': 'لبن خالي الدسم|حليب', 'Yogurt (plain, whole)': 'زبادي|يوغورت',
 'Greek yogurt (0% fat)': 'زبادي يوناني', 'Cottage cheese': 'جبنة قريش|جبن قريش', 'Feta cheese': 'جبنة فيتا|جبنة بيضا|جبن أبيض',
 'Cheddar cheese': 'جبنة شيدر|جبنة رومي', 'Mozzarella cheese': 'جبنة موتزاريلا', 'Butter': 'زبدة', 'Labneh': 'لبنة',
 'Chicken breast (cooked)': 'صدور فراخ|فراخ|دجاج', 'Chicken thigh (cooked, skinless)': 'ورك فراخ|وراك فراخ|دجاج',
 'Beef (lean, cooked)': 'لحمة بقري|لحم|لحمة', 'Ground beef 90% lean (cooked)': 'لحمة مفرومة|كفتة|لحم مفروم',
 'Lamb (cooked)': 'لحم ضاني|ضأن|لحمة', 'Liver (beef, cooked)': 'كبدة', 'Turkey breast (cooked)': 'صدور ديك رومي|رومي',
 'Tuna (canned in water)': 'تونة', 'Salmon (cooked)': 'سلمون', 'Tilapia (cooked)': 'بلطي|سمك', 'Shrimp (cooked)': 'جمبري|جمباري',
 'Sardines (canned in oil)': 'سردين', 'White rice (cooked)': 'رز أبيض|أرز أبيض|رز مصري', 'Brown rice (cooked)': 'رز بني|أرز بني',
 'Basmati rice (cooked)': 'رز بسمتي|أرز بسمتي', 'Rice (uncooked)': 'رز نيء|أرز|رز', 'Pasta (cooked)': 'مكرونة|معكرونة',
 'Whole wheat pasta (cooked)': 'مكرونة قمح كامل', 'Vermicelli (cooked)': 'شعرية', 'Couscous (cooked)': 'كسكسي',
 'Oats (dry)': 'شوفان', 'Oatmeal (cooked in water)': 'شوفان مطبوخ', 'Bulgur (cooked)': 'برغل', 'Freekeh (cooked)': 'فريك',
 'Quinoa (cooked)': 'كينوا', 'Baladi bread': 'عيش بلدي|خبز بلدي', 'White bread': 'عيش فينو|عيش أبيض|خبز', 'Whole wheat bread': 'عيش توست أسمر|عيش أسمر|خبز قمح كامل',
 'Toast (1 slice)': 'توست|عيش توست', 'Pita bread': 'عيش شامي|خبز شامي', 'Corn flakes': 'كورن فليكس',
 'Potato (boiled)': 'بطاطس مسلوقة|بطاطا', 'Potato (baked)': 'بطاطس مشوية|بطاطا', 'Sweet potato (baked)': 'بطاطا حلوة|بطاطس حلوة',
 'French fries': 'بطاطس مقلية|شيبسي', 'Lentils (cooked)': 'عدس', 'Chickpeas (cooked)': 'حمص', 'Fava beans / Foul (cooked)': 'فول|فول مدمس',
 'Kidney beans (cooked)': 'فاصوليا حمرا|لوبيا حمراء', 'White beans (cooked)': 'فاصوليا بيضا', 'Hummus': 'حمص بالطحينة|حمص',
 'Tahini': 'طحينة', 'Falafel (1 piece)': 'طعمية|فلافل', 'Tomato': 'طماطم|بندورة', 'Cucumber': 'خيار', 'Lettuce': 'خس', 'Carrot': 'جزر',
 'Onion': 'بصل', 'Garlic': 'ثوم', 'Bell pepper': 'فلفل رومي|فلفل ألوان', 'Broccoli (cooked)': 'بروكلي', 'Cauliflower (cooked)': 'قرنبيط|قنبيط',
 'Spinach (cooked)': 'سبانخ', 'Zucchini (cooked)': 'كوسة', 'Eggplant (cooked)': 'باذنجان', 'Green beans (cooked)': 'فاصوليا خضرا|فاصوليا',
 'Peas (cooked)': 'بسلة', 'Okra (cooked)': 'بامية', 'Cabbage': 'كرنب|ملفوف', 'Molokhia (cooked)': 'ملوخية', 'Mushrooms': 'مشروم|عيش غراب',
 'Corn (cooked)': 'درة|ذرة', 'Pumpkin (cooked)': 'قرع|يقطين', 'Banana': 'موز', 'Apple': 'تفاح', 'Orange': 'برتقال', 'Mandarin': 'يوسفي|مندلينا',
 'Grapes': 'عنب', 'Strawberries': 'فراولة', 'Watermelon': 'بطيخ', 'Mango': 'مانجو|مانجا', 'Pomegranate': 'رمان', 'Dates': 'بلح|تمر',
 'Figs (fresh)': 'تين', 'Guava': 'جوافة', 'Peach': 'خوخ', 'Pear': 'كمثرى', 'Pineapple': 'أناناس', 'Avocado': 'أفوكادو', 'Raisins': 'زبيب',
 'Almonds': 'لوز', 'Walnuts': 'عين جمل|جوز', 'Peanuts': 'فول سوداني|سوداني', 'Peanut butter': 'زبدة فول سوداني', 'Cashews': 'كاجو',
 'Pistachios': 'فستق', 'Chia seeds': 'شيا', 'Olive oil (1 tbsp)': 'زيت زيتون', 'Vegetable oil (1 tbsp)': 'زيت|زيت نباتي',
 'Ghee (1 tbsp)': 'سمنة|سمن', 'Olives': 'زيتون', 'Honey (1 tbsp)': 'عسل', 'Sugar (1 tsp)': 'سكر', 'Dark chocolate 70%': 'شوكولاتة داكنة|شيكولاتة',
 'Orange juice': 'عصير برتقال', 'Whey protein (1 scoop)': 'واي بروتين|بروتين', 'Tea (no sugar)': 'شاي', 'Black coffee': 'قهوة',
 'Koshari': 'كشري|كشرى', "Ta'ameya sandwich": 'ساندوتش طعمية|ساندوتش فلافل', 'Shawarma chicken sandwich': 'شاورما فراخ|شاورما',
}
assert set(ARABIC) == {f[0] for f in FOODS}, set(ARABIC) ^ {f[0] for f in FOODS}

# ---------------------------------------------------------------- muscles
SPORTS = ["Bodybuilding", "Powerlifting", "Calisthenics", "CrossFit",
          "Hyrox", "Endurance", "Kickboxing", "MMA", "Jiu-Jitsu"]
GROUPS = ["Chest","Back","Shoulders","Biceps","Triceps","Forearms","Legs","Abs","Core"]
HEADS = [
 ("Chest","Upper Chest"),("Chest","Mid Chest"),("Chest","Lower Chest"),
 ("Back","Lats"),("Back","Upper Back"),("Back","Mid Back"),("Back","Lower Back"),
 ("Shoulders","Front Delt"),("Shoulders","Side Delt"),("Shoulders","Rear Delt"),
 ("Biceps","Short Head"),("Biceps","Long Head"),("Biceps","Brachialis"),
 ("Triceps","Long Head"),("Triceps","Lateral Head"),("Triceps","Medial Head"),
 ("Forearms","Flexors"),("Forearms","Extensors"),
 ("Legs","Quads"),("Legs","Hamstrings"),("Legs","Glutes"),("Legs","Calves"),("Legs","Adductors"),
 ("Abs","Upper Abs"),("Abs","Lower Abs"),
 ("Core","Obliques"),("Core","Transverse Abdominis"),("Core","Spinal Erectors"),
]

# ---------------------------------------------------------------- splits
ALL = ['Chest','Back','Shoulders','Biceps','Triceps','Forearms','Legs','Abs','Core']
UP = ['Chest','Back','Shoulders','Biceps','Triceps']
LOW = ['Legs','Abs','Core']
PUSH = ['Chest','Shoulders','Triceps']
PULL = ['Back','Biceps','Forearms']
R = ('Rest', True, [])
def D(label, groups): return (label, False, groups)
SPLITS = [
 ("Full Body", 2, 4, "Every major muscle group in each session",
   [D('Full Body',ALL), R, D('Full Body',ALL), R, D('Full Body',ALL), R, R]),
 ("Upper / Lower", 4, 4, "Alternate upper-body and lower-body days",
   [D('Upper',UP), D('Lower',LOW), R, D('Upper',UP), D('Lower',LOW), R, R]),
 ("Push / Pull / Legs (PPL)", 3, 6, "Pushing muscles, pulling muscles, then legs",
   [D('Push',PUSH), D('Pull',PULL), D('Legs',LOW), D('Push',PUSH), D('Pull',PULL), D('Legs',LOW), R]),
 ('Body Part ("Bro") Split', 5, 5, "One muscle group per day",
   [D('Chest',['Chest']), D('Back',['Back']), D('Shoulders',['Shoulders']), D('Legs',['Legs']),
    D('Arms',['Biceps','Triceps','Forearms']), R, R]),
 ("Arnold Split", 6, 6, "Chest + Back, Shoulders + Arms, Legs, repeated twice",
   [D('Chest + Back',['Chest','Back']), D('Shoulders + Arms',['Shoulders','Biceps','Triceps','Forearms']), D('Legs',LOW),
    D('Chest + Back',['Chest','Back']), D('Shoulders + Arms',['Shoulders','Biceps','Triceps','Forearms']), D('Legs',LOW), R]),
 ("Anterior / Posterior", 4, 4, "Front-of-body days alternate with back-of-body days",
   [D('Anterior',['Chest','Shoulders','Biceps','Abs']), D('Posterior',['Back','Triceps','Legs','Core']), R,
    D('Anterior',['Chest','Shoulders','Biceps','Abs']), D('Posterior',['Back','Triceps','Legs','Core']), R, R]),
 ("Hybrid", 5, 5, "Upper/Lower followed by Push/Pull/Legs",
   [D('Upper',UP), D('Lower',LOW), D('Push',PUSH), D('Pull',PULL), D('Legs',LOW), R, R]),
 ("Hybrid Athlete (Strength + Endurance)", 5, 6,
  "Lifting for strength and muscle, plus running, swimming and Hyrox or CrossFit conditioning in the same week",
   [D('Lower Strength',LOW), D('Intervals / Tempo Run',[]), D('Upper Strength',UP),
    D('Zone 2 Run / Swim',[]), D('Hyrox / CrossFit Conditioning',['Legs','Back','Core','Forearms']),
    D('Long Run / Long Ride',[]), R]),
 ("Hybrid Athlete (Strength + Combat)", 5, 6,
  "Lifting and calisthenics with kickboxing, MMA and jiu-jitsu sessions in the same week",
   [D('Lower Strength',LOW), D('Kickboxing / MMA Skills',[]), D('Upper Strength',UP),
    D('Jiu-Jitsu / Grappling',[]), D('Calisthenics + Conditioning',['Back','Chest','Shoulders','Triceps','Abs','Core']),
    D('Sparring or Long Cardio',[]), R]),
]

# ---------------------------------------------------------------- exercises
# name, sport, equipment, primary heads, secondary heads
E = []
def ex(name, sport, eq, prim, sec=()): E.append((name, sport, eq, list(prim), list(sec)))
B, P, C = "Bodybuilding", "Powerlifting", "Calisthenics"
# chest
ex('Incline Dumbbell Press',B,'Dumbbell',['Chest/Upper Chest'],['Shoulders/Front Delt','Triceps/Lateral Head'])
ex('Incline Barbell Press',B,'Barbell',['Chest/Upper Chest'],['Shoulders/Front Delt','Triceps/Lateral Head'])
ex('Low-to-High Cable Fly',B,'Cable',['Chest/Upper Chest'],['Shoulders/Front Delt'])
ex('Flat Barbell Bench Press',B,'Barbell',['Chest/Mid Chest'],['Triceps/Lateral Head','Shoulders/Front Delt'])
ex('Flat Dumbbell Press',B,'Dumbbell',['Chest/Mid Chest'],['Triceps/Lateral Head','Shoulders/Front Delt'])
ex('Machine Chest Press',B,'Machine',['Chest/Mid Chest'],['Triceps/Lateral Head'])
ex('Cable Fly',B,'Cable',['Chest/Mid Chest'])
ex('Pec Deck',B,'Machine',['Chest/Mid Chest'])
ex('Push-up',C,'Bodyweight',['Chest/Mid Chest'],['Triceps/Lateral Head','Shoulders/Front Delt'])
ex('Decline Barbell Press',B,'Barbell',['Chest/Lower Chest'],['Triceps/Lateral Head'])
ex('High-to-Low Cable Fly',B,'Cable',['Chest/Lower Chest'])
ex('Chest Dip',C,'Bodyweight',['Chest/Lower Chest'],['Triceps/Lateral Head'])
# back
ex('Pull-up',C,'Bodyweight',['Back/Lats'],['Biceps/Long Head','Biceps/Brachialis'])
ex('Chin-up',C,'Bodyweight',['Back/Lats','Biceps/Short Head'],['Biceps/Brachialis'])
ex('Lat Pulldown',B,'Cable',['Back/Lats'],['Biceps/Short Head'])
ex('Single-arm Dumbbell Row',B,'Dumbbell',['Back/Lats'],['Back/Mid Back'])
ex('Straight-arm Pulldown',B,'Cable',['Back/Lats'])
ex('Barbell Row',B,'Barbell',['Back/Mid Back'],['Back/Lats','Biceps/Short Head'])
ex('Seated Cable Row',B,'Cable',['Back/Mid Back'],['Back/Lats','Biceps/Short Head'])
ex('T-Bar Row',B,'Machine',['Back/Mid Back'],['Back/Lats'])
ex('Barbell Shrug',B,'Barbell',['Back/Upper Back'],['Forearms/Flexors'])
ex('Deadlift',P,'Barbell',['Back/Lower Back','Legs/Hamstrings','Legs/Glutes'],['Back/Upper Back','Forearms/Flexors'])
ex('Back Extension',B,'Bodyweight',['Back/Lower Back'],['Legs/Glutes','Legs/Hamstrings'])
# shoulders
ex('Overhead Press',B,'Barbell',['Shoulders/Front Delt'],['Triceps/Lateral Head','Shoulders/Side Delt'])
ex('Seated Dumbbell Shoulder Press',B,'Dumbbell',['Shoulders/Front Delt'],['Shoulders/Side Delt','Triceps/Lateral Head'])
ex('Lateral Raise',B,'Dumbbell',['Shoulders/Side Delt'])
ex('Cable Lateral Raise',B,'Cable',['Shoulders/Side Delt'])
ex('Face Pull',B,'Cable',['Shoulders/Rear Delt'],['Back/Upper Back'])
ex('Reverse Pec Deck',B,'Machine',['Shoulders/Rear Delt'],['Back/Upper Back'])
ex('Rear Delt Dumbbell Fly',B,'Dumbbell',['Shoulders/Rear Delt'])
# biceps
ex('Incline Dumbbell Curl',B,'Dumbbell',['Biceps/Long Head'])
ex('Bayesian Cable Curl',B,'Cable',['Biceps/Long Head'])
ex('Preacher Curl',B,'EZ Bar',['Biceps/Short Head'],['Biceps/Brachialis'])
ex('Spider Curl',B,'Dumbbell',['Biceps/Short Head'])
ex('Barbell Curl',B,'Barbell',['Biceps/Short Head','Biceps/Long Head'])
ex('Hammer Curl',B,'Dumbbell',['Biceps/Brachialis'],['Forearms/Extensors'])
# triceps
ex('Overhead Triceps Extension',B,'Cable',['Triceps/Long Head'])
ex('Skull Crusher',B,'EZ Bar',['Triceps/Long Head'],['Triceps/Medial Head'])
ex('Triceps Pushdown',B,'Cable',['Triceps/Lateral Head'])
ex('Close-grip Bench Press',B,'Barbell',['Triceps/Lateral Head','Triceps/Medial Head'],['Chest/Mid Chest'])
ex('Reverse-grip Pushdown',B,'Cable',['Triceps/Medial Head'])
ex('Bench Dip',C,'Bodyweight',['Triceps/Lateral Head'],['Chest/Lower Chest'])
# forearms
ex('Wrist Curl',B,'Dumbbell',['Forearms/Flexors'])
ex('Reverse Wrist Curl',B,'Dumbbell',['Forearms/Extensors'])
ex("Farmer's Carry",B,'Dumbbell',['Forearms/Flexors'],['Back/Upper Back'])
# legs
ex('Back Squat',P,'Barbell',['Legs/Quads'],['Legs/Glutes','Core/Spinal Erectors'])
ex('Front Squat',P,'Barbell',['Legs/Quads'],['Core/Spinal Erectors'])
ex('Leg Press',B,'Machine',['Legs/Quads'],['Legs/Glutes'])
ex('Leg Extension',B,'Machine',['Legs/Quads'])
ex('Bulgarian Split Squat',B,'Dumbbell',['Legs/Quads','Legs/Glutes'])
ex('Walking Lunge',B,'Dumbbell',['Legs/Quads','Legs/Glutes'],['Legs/Hamstrings'])
ex('Romanian Deadlift',B,'Barbell',['Legs/Hamstrings'],['Legs/Glutes','Back/Lower Back'])
ex('Lying Leg Curl',B,'Machine',['Legs/Hamstrings'])
ex('Seated Leg Curl',B,'Machine',['Legs/Hamstrings'])
ex('Hip Thrust',B,'Barbell',['Legs/Glutes'],['Legs/Hamstrings'])
ex('Cable Kickback',B,'Cable',['Legs/Glutes'])
ex('Standing Calf Raise',B,'Machine',['Legs/Calves'])
ex('Seated Calf Raise',B,'Machine',['Legs/Calves'])
ex('Hip Adduction Machine',B,'Machine',['Legs/Adductors'])
# abs & core
ex('Hanging Leg Raise',C,'Bodyweight',['Abs/Lower Abs'],['Forearms/Flexors'])
ex('Reverse Crunch',C,'Bodyweight',['Abs/Lower Abs'])
ex('Cable Crunch',B,'Cable',['Abs/Upper Abs'])
ex('Crunch',C,'Bodyweight',['Abs/Upper Abs'])
ex('Plank',C,'Bodyweight',['Core/Transverse Abdominis'],['Abs/Upper Abs'])
ex('Russian Twist',C,'Bodyweight',['Core/Obliques'])
ex('Pallof Press',B,'Cable',['Core/Obliques','Core/Transverse Abdominis'])
ex('Bird Dog',C,'Bodyweight',['Core/Spinal Erectors'])

# shrugs (own filter in the app)
ex('Dumbbell Shrug',B,'Dumbbell',['Back/Upper Back'],['Forearms/Flexors'])
ex('Smith Machine Shrug',B,'Machine',['Back/Upper Back'])
ex('Cable Shrug',B,'Cable',['Back/Upper Back'])
ex('Trap Bar Shrug',B,'Barbell',['Back/Upper Back'],['Forearms/Flexors'])
# more abs / core / forearms
ex('Ab Wheel Rollout',C,'Bodyweight',['Abs/Upper Abs','Core/Transverse Abdominis'])
ex('Dead Hang',C,'Bodyweight',['Forearms/Flexors'],['Back/Lats'])
ex('Dead Bug',C,'Bodyweight',['Core/Transverse Abdominis'])
ex('Side Plank',C,'Bodyweight',['Core/Obliques'])
# calisthenics skills
CF, H, EN, KB, MM, BJ = "CrossFit", "Hyrox", "Endurance", "Kickboxing", "MMA", "Jiu-Jitsu"
ex('Muscle-up',C,'Bodyweight',['Back/Lats'],['Triceps/Long Head','Chest/Lower Chest'])
ex('Pistol Squat',C,'Bodyweight',['Legs/Quads','Legs/Glutes'],['Core/Transverse Abdominis'])
ex('Handstand Push-up',C,'Bodyweight',['Shoulders/Front Delt'],['Triceps/Lateral Head'])
ex('Pike Push-up',C,'Bodyweight',['Shoulders/Front Delt'],['Triceps/Lateral Head'])
ex('Archer Push-up',C,'Bodyweight',['Chest/Mid Chest'],['Triceps/Lateral Head'])
ex('Inverted Row',C,'Bodyweight',['Back/Mid Back'],['Biceps/Short Head'])
ex('L-sit',C,'Bodyweight',['Abs/Lower Abs'],['Triceps/Lateral Head'])
ex('Dragon Flag',C,'Bodyweight',['Abs/Lower Abs','Abs/Upper Abs'])
ex('Nordic Hamstring Curl',C,'Bodyweight',['Legs/Hamstrings'])
ex('Bodyweight Squat',C,'Bodyweight',['Legs/Quads'],['Legs/Glutes'])
# CrossFit
ex('Thruster',CF,'Barbell',['Legs/Quads','Shoulders/Front Delt'],['Legs/Glutes','Triceps/Lateral Head'])
ex('Kettlebell Swing',CF,'Kettlebell',['Legs/Glutes','Legs/Hamstrings'],['Back/Lower Back'])
ex('Box Jump',CF,'Bodyweight',['Legs/Quads','Legs/Glutes'],['Legs/Calves'])
ex('Power Clean',CF,'Barbell',['Legs/Glutes','Back/Upper Back'],['Legs/Quads','Legs/Hamstrings'])
ex('Toes-to-Bar',CF,'Bodyweight',['Abs/Lower Abs'],['Forearms/Flexors','Back/Lats'])
ex('Burpee',CF,'Bodyweight',['Chest/Mid Chest','Legs/Quads'],['Shoulders/Front Delt'])
ex('Dumbbell Snatch',CF,'Dumbbell',['Shoulders/Front Delt','Legs/Glutes'],['Back/Upper Back'])
# Hyrox stations
ex('Sled Push',H,'Sled',['Legs/Quads','Legs/Glutes'],['Legs/Calves'])
ex('Sled Pull',H,'Sled',['Back/Mid Back','Legs/Glutes'],['Biceps/Short Head'])
ex('Burpee Broad Jump',H,'Bodyweight',['Legs/Quads','Legs/Glutes'],['Chest/Mid Chest'])
ex('Sandbag Lunges',H,'Sandbag',['Legs/Quads','Legs/Glutes'])
ex('Wall Ball',H,'Medicine Ball',['Legs/Quads','Shoulders/Front Delt'],['Legs/Glutes'])
ex('SkiErg',H,'Machine',['Back/Lats'],['Triceps/Long Head','Core/Obliques'])
# endurance support work
ex('Step-up',EN,'Dumbbell',['Legs/Quads','Legs/Glutes'])
ex('Single-leg Romanian Deadlift',EN,'Dumbbell',['Legs/Hamstrings','Legs/Glutes'],['Core/Spinal Erectors'])
ex('Single-leg Calf Raise',EN,'Bodyweight',['Legs/Calves'])
# combat sports (log each round or drill as a set)
ex('Heavy Bag Rounds',KB,'Heavy Bag',['Shoulders/Front Delt','Core/Obliques'])
ex('Pad Work Rounds',KB,'Pads',['Shoulders/Front Delt','Core/Obliques'])
ex('Shadow Boxing Rounds',KB,'Bodyweight',['Shoulders/Front Delt'],['Legs/Calves'])
ex('Kickboxing Sparring Rounds',KB,'Partner',['Core/Obliques'],['Legs/Quads'])
ex('Takedown Drill',MM,'Partner',['Legs/Quads','Legs/Glutes'],['Back/Lower Back'])
ex('Sprawl',MM,'Bodyweight',['Legs/Quads','Core/Transverse Abdominis'])
ex('Ground and Pound Bag Rounds',MM,'Heavy Bag',['Shoulders/Front Delt','Triceps/Lateral Head'])
ex('MMA Sparring Rounds',MM,'Partner',['Core/Obliques'],['Legs/Quads'])
ex('Hip Escape (Shrimp)',BJ,'Bodyweight',['Core/Obliques','Legs/Glutes'])
ex('Guard Pass Drill',BJ,'Partner',['Legs/Quads','Core/Transverse Abdominis'])
ex('Bridge and Roll',BJ,'Bodyweight',['Legs/Glutes','Core/Spinal Erectors'])
ex('Jiu-Jitsu Rolling Rounds',BJ,'Partner',['Core/Obliques'],['Forearms/Flexors'])

# ---------------------------------------------------------------- Dart output
out = []
w = out.append
w("// GENERATED by tool/gen_seed.py. Do not edit by hand; edit the script and re-run it.")
w("")
w("class SeedFood {")
w("  const SeedFood(this.id, this.name, this.servingG, this.calories, this.proteinG, this.carbsG, this.fatG);")
w("  final String id, name;")
w("  final double servingG, calories, proteinG, carbsG, fatG;")
w("}")
w("")
w("class SeedNamed {")
w("  const SeedNamed(this.id, this.name);")
w("  final String id, name;")
w("}")
w("")
w("class SeedHead {")
w("  const SeedHead(this.id, this.groupId, this.name);")
w("  final String id, groupId, name;")
w("}")
w("")
w("class SeedExercise {")
w("  const SeedExercise(this.id, this.name, this.sportId, this.equipment, this.primary, this.secondary);")
w("  final String id, name, sportId, equipment;")
w("  final List<String> primary, secondary; // muscle head ids")
w("}")
w("")
w("class SeedSplit {")
w("  const SeedSplit(this.id, this.name, this.daysMin, this.daysMax, this.description, this.days);")
w("  final String id, name, description;")
w("  final int daysMin, daysMax;")
w("  final List<SeedSplitDay> days; // 7 entries, Monday first")
w("}")
w("")
w("class SeedSplitDay {")
w("  const SeedSplitDay(this.id, this.dayIndex, this.label, this.isRest, this.groupIds);")
w("  final String id, label;")
w("  final int dayIndex;")
w("  final bool isRest;")
w("  final List<String> groupIds;")
w("}")
w("")
w("const seedFoods = <SeedFood>[")
for n, s, k, p, c, f in FOODS:
    w(f"  SeedFood({d(uid('food', n))}, {d(n)}, {s}, {k}, {p}, {c}, {f}),")
w("];\n")
w("/// Arabic names per food id: shown name first, other words after '|' also find the food.")
w("const seedFoodArabic = <String, String>{")
for n, *_ in FOODS: w(f"  {d(uid('food', n))}: {d(ARABIC[n])},")
w("};\n")
w("const seedSports = <SeedNamed>[")
for n in SPORTS: w(f"  SeedNamed({d(uid('sport', n))}, {d(n)}),")
w("];\n")
w("const seedMuscleGroups = <SeedNamed>[")
for n in GROUPS: w(f"  SeedNamed({d(uid('group', n))}, {d(n)}),")
w("];\n")
w("const seedMuscleHeads = <SeedHead>[")
for g, h in HEADS: w(f"  SeedHead({d(uid('head', g+'/'+h))}, {d(uid('group', g))}, {d(h)}),")
w("];\n")
w("const seedExercises = <SeedExercise>[")
def idl(items): return "[" + ", ".join(d(uid('head', x)) for x in items) + "]"
for n, sp, eq, pr, se in E:
    for x in pr + se: assert x in [g+'/'+h for g, h in HEADS], x
    w(f"  SeedExercise({d(uid('exercise', n))}, {d(n)}, {d(uid('sport', sp))}, {d(eq)}, {idl(pr)}, {idl(se)}),")
w("];\n")
w("const seedSplits = <SeedSplit>[")
for n, mn, mx, desc, days in SPLITS:
    w(f"  SeedSplit({d(uid('split', n))}, {d(n)}, {mn}, {mx}, {d(desc)}, [")
    for i, (label, rest, groups) in enumerate(days, 1):
        gids = "[" + ", ".join(d(uid('group', g)) for g in groups) + "]"
        w(f"    SeedSplitDay({d(uid('splitday', n+str(i)))}, {i}, {d(label)}, {'true' if rest else 'false'}, {gids}),")
    w("  ]),")
w("];")
pathlib.Path('lib/core/seed/seed_data.dart').write_text("\n".join(out) + "\n")

# ---------------------------------------------------------------- SQL output
s = []
a = s.append
a("-- Seed data for fitness_schema.sql: sports, muscles, splits, exercises, natural foods.")
a("-- GENERATED by fitness_app/tool/gen_seed.py with fixed ids (the same ids the app seeds locally).")
a("-- Safe to re-run: existing rows are skipped. Run AFTER fitness_schema.sql.")
a("begin;\n")
a("insert into sports (id, name) values")
a(",\n".join(f"  ({q(uid('sport', n))}, {q(n)})" for n in SPORTS) + "\non conflict do nothing;\n")
a("insert into muscle_groups (id, name) values")
a(",\n".join(f"  ({q(uid('group', n))}, {q(n)})" for n in GROUPS) + "\non conflict do nothing;\n")
a("insert into muscle_heads (id, muscle_group_id, name) values")
a(",\n".join(f"  ({q(uid('head', g+'/'+h))}, {q(uid('group', g))}, {q(h)})" for g, h in HEADS) + "\non conflict do nothing;\n")
a("insert into workout_splits (id, name, days_per_week_min, days_per_week_max, description) values")
a(",\n".join(f"  ({q(uid('split', n))}, {q(n)}, {mn}, {mx}, {q(desc)})" for n, mn, mx, desc, _ in SPLITS) + "\non conflict do nothing;\n")
rows = []
for n, _, _, _, days in SPLITS:
    for i, (label, rest, groups) in enumerate(days, 1):
        arr = "array[" + ", ".join(q(uid('group', g)) for g in groups) + "]::uuid[]" if groups else "'{}'::uuid[]"
        rows.append(f"  ({q(uid('splitday', n+str(i)))}, {q(uid('split', n))}, {i}, {q(label)}, {'true' if rest else 'false'}, {arr})")
a("insert into split_days (id, split_id, day_index, label, is_rest, muscle_group_ids) values")
a(",\n".join(rows) + "\non conflict do nothing;\n")
a("insert into exercises (id, name, sport_id, equipment) values")
a(",\n".join(f"  ({q(uid('exercise', n))}, {q(n)}, {q(uid('sport', sp))}, {q(eq)})" for n, sp, eq, _, _ in E) + "\non conflict do nothing;\n")
rows = []
for n, _, _, pr, se in E:
    for h in pr: rows.append(f"  ({q(uid('exercise', n))}, {q(uid('head', h))}, 'primary')")
    for h in se: rows.append(f"  ({q(uid('exercise', n))}, {q(uid('head', h))}, 'secondary')")
a("insert into exercise_muscles (exercise_id, muscle_head_id, role) values")
a(",\n".join(rows) + "\non conflict do nothing;\n")
a("insert into foods (id, name, brand, serving_g, calories, protein_g, carbs_g, fat_g) values")
a(",\n".join(f"  ({q(uid('food', n))}, {q(n)}, null, {sv}, {k}, {p}, {c}, {f})" for n, sv, k, p, c, f in FOODS) + "\non conflict do nothing;\n")
a("commit;")
pathlib.Path('../fitness_seed.sql').write_text("\n".join(s) + "\n")
print(f"foods={len(FOODS)} exercises={len(E)} heads={len(HEADS)} splits={len(SPLITS)}")
