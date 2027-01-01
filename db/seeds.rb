# Demo catalog for development. Card names are made up.
return unless Rails.env.development?

[
  [ "星詠みの竜 アストラ", "暁の星図", "001/100", "SR", 3200 ],
  [ "森の番人 ミモザ", "暁の星図", "014/100", "R", 450 ],
  [ "蒼海の剣士 ナギ", "潮騒の王国", "027/080", "SR", 1800 ],
  [ "灯火の魔導書", "潮騒の王国", "063/080", "C", 80 ],
  [ "雷鳴の獣 ヴォルグ", "暁の星図", "045/100", "UR", 12800 ],
  [ "小さな発明家 ピコ", "歯車の街", "008/060", "U", 150 ]
].each do |name, set_name, number, rarity, price|
  card = Card.find_or_create_by!(game: "Stellar Chronicle", set_name: set_name, card_number: number, rarity: rarity) do |c|
    c.name = name
    c.description = "開発確認用のサンプルカードです。"
  end
  card.listings.find_or_create_by!(condition: "S", language: "ja", finish: "normal") { |l| l.assign_attributes(price_yen: price, stock: 8) }
  card.listings.find_or_create_by!(condition: "B", language: "ja", finish: "normal") { |l| l.assign_attributes(price_yen: price * 6 / 10, stock: 3) }
end
